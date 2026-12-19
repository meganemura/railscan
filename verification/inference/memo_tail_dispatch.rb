# frozen_string_literal: true
require_relative "normal_tail_graph"

module MemoTailDispatch
  module_function

  def getters(rows,models,closed)
    rows.filter_map do |key,row|
      next unless key[1] == :singleton && closed.include?(key.first)
      write = NormalTailGraph.tail(row)
      next unless Prism::InstanceVariableOrWriteNode === write
      call = write.value
      next unless Prism::CallNode === call && call.name == :find_by! && !call.block &&
        Prism::ConstantReadNode === call.receiver && !call.safe_navigation? && call.arguments&.arguments&.one?
      model = call.receiver.name.to_s
      next unless models.include?(model)
      args = call.arguments.arguments.first
      next unless Prism::KeywordHashNode === args && args.elements.any? && args.elements.all? do |pair|
        Prism::AssocNode === pair && Prism::SymbolNode === pair.key && Prism::StringNode === pair.value
      end
      writes = []
      rows.each do |other,definition|
        next unless other.take(2) == key.take(2)
        definition[:fn].breadth_first_search do |node|
          if Prism::CallNode === node && %i[instance_variable_set class_eval define_method].include?(node.name)
            writes << node
          elsif node.type.to_s.start_with?("instance_variable_") && node.name == write.name &&
              !node.is_a?(Prism::InstanceVariableReadNode)
            writes << node
          end
          false
        end
      end
      next unless writes == [write]
      [key,{model:,getter:key,field:write.name,source:row[:digest],call:NormalTailGraph.site(row,call),
        requires:"unique singleton field write including initial state, ordinary bang finder and closed model dispatch"}]
    end.to_h
  end

  def build(rows,models:,closed:,boot:)
    return [{},{}] unless boot
    seeds = getters(rows,models,closed)
    links = {}
    rows.each do |key,row|
      next unless closed.include?(key.first)
      call = NormalTailGraph.tail(row)
      next unless Prism::CallNode === call && !call.safe_navigation? && !call.block
      receiver = call.receiver
      deps = [boot,"exact ordinary dispatch including constant resolution and subclass methods"]
      target = case receiver
      when nil, Prism::SelfNode then [*key.take(2),call.name]
      when Prism::ConstantReadNode then [receiver.name.to_s,:singleton,call.name]
      when Prism::CallNode
        next if receiver.receiver || receiver.block || receiver.arguments
        seed = seeds[[*key.take(2),receiver.name]] or next
        deps << seed
        [seed[:model],:instance,call.name]
      end
      next unless target && rows[target] && closed.include?(target.first)
      links[NormalTailGraph.site(row,call)] = {targets:[target],complete:true,
        dependencies:deps+[rows[target][:digest]]}
    end
    [seeds,links]
  end
end
