# frozen_string_literal: true
require "prism"
require "rbs"
require "digest"
require "json"

module RecordFold
  module_function

  def local?(node,name)
    Prism::LocalVariableReadNode === node && node.depth.zero? && node.name == name
  end

  # Expression transfer only. Receiver projection and dispatch are premises,
  # never inferred from the spelling of a call.
  def derive(call,model,projection,dispatch,saved:)
    return unless Prism::CallNode === call && call.name == :each_with_object && !call.safe_navigation?
    return unless dispatch == "Enumerable#each_with_object"
    args = call.arguments&.arguments
    return unless args&.one? && Prism::HashNode === args.first && args.first.elements.empty?
    block = call.block
    return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters && block.parameters.locals.empty?
    params = block.parameters.parameters&.compact_child_nodes
    return unless params&.size == 2 && params.all? { Prism::RequiredParameterNode === _1 }
    item,memo = params.map(&:name)
    return if item == memo
    record_write(call,model,projection,dispatch,item,memo,saved:,depth:0)
  end

  def record_write(call,model,projection,dispatch,item,memo,saved:,depth:)
    block = call.block
    return unless Prism::StatementsNode === block.body && block.body.body.one?
    write = block.body.body.first
    return unless Prism::CallNode === write && write.name == :[]= && !write.block && !write.safe_navigation? && Prism::LocalVariableReadNode === write.receiver && write.receiver.name == memo && write.receiver.depth == depth
    return unless write.arguments&.arguments&.size == 2
    key,record = write.arguments.arguments
    return unless Prism::HashNode === record && !record.elements.empty?
    return unless saved == true || saved == false
    reads = []
    dependencies = []
    read = lambda do |n|
      next unless Prism::CallNode === n && local?(n.receiver,item) && !n.arguments && !n.block && !n.safe_navigation?
      col = n.name.to_s
      next unless projection.include?(col)
      matched = model.fetch("attributes").select { _1["name"] == col }
      next unless matched.one?
      field = matched.first
      next unless field["type"].to_s.start_with?("ActiveRecord::","ActiveModel::")
      type = field["reads"]
      next unless type&.match?(/\A(?:bool|::Integer|::String)\??\z/)
      next unless [true,false].include?(field["null"])
      reads << [n.location.start_offset,field.dup.freeze]
      next type if type.end_with?("?")
      next "#{type}?" if field["null"] || !saved
      dependencies << ["P-SAVED",model.fetch("name"),col]
      type
    end
    kt = read.call(key) or return
    fields = {}
    record.elements.each do |pair|
      return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
      name = pair.key.unescaped
      return unless name.match?(/\A[a-z_]\w*\z/) && !fields.key?(name)
      fields[name] = read.call(pair.value) or return
    end
    value = "{ " + fields.map { |k,v| "#{k}: #{v}" }.join(", ") + " }"
    result = "::Hash[#{kt}, #{value}]"
    RBS::Parser.parse_type(result)
    {result:,dependencies:,dispatch:,projection:projection.dup.freeze,reads:,model:model.fetch("name"),site:call.location.start_offset,
      sha:Digest::SHA256.hexdigest(call.slice),verified:false,
      requires:"ordinary projected records with declared non-nil types or nil, P-SAVED only for listed dependencies, exact generated readers, fresh standard Hash#[]=, normal exit"}
  end
end
