# frozen_string_literal: true
require_relative "yielded_contract"

# Transfer the implementation shape as an explicit hypothesis, never
# the synthetic receiver's binding. The target's runtime owner, source
# and spawned implementation still have to be checked independently.
module SpawnPaths
  module_function
  def trace(call,row,models,templates)
    return unless Prism::CallNode === call && !call.block && !call.safe_navigation? && !call.attribute_write?
    recv = call.receiver
    if Prism::ConstantReadNode === recv || (!recv && row[:key][1] == :singleton)
      model = recv ? recv.name.to_s : row[:key].first
      return unless models.include?(model)
      input = {model:,steps:[],verified:false,assumes:["standard class delegation to same-model relation",
        "exact model and framework dispatch","target methods match template and stable spawn contracts"]}
    else
      input = trace(recv,row,models,templates) or return
    end
    args = call.arguments&.arguments.to_a
    return if args.any? { |a| %i[splat_node forwarding_arguments_node block_argument_node].include?(a.type) }
    rule = case call.name
    when :all
      return unless args.empty?
      "model all"
    when :where
      return if args.empty?
      "nonempty argument list; no WhereChain"
    else
      templates[call.name] or return
    end
    input.merge(steps:input[:steps]+[{site:NormalTailGraph.site(row,call),rule:}])
  end

  def catalog(rows,models,templates)
    paths = {}
    returns = {}
    rows.each do |key,row|
      nodes = [row[:fn]]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.grep(Prism::CallNode).each do |call|
        chain = trace(call,row,models,templates) or next
        paths[NormalTailGraph.site(row,call)] = chain
        next unless YieldedContract.normal(row[:fn]) == call
        returns[key] = row.except(:fn).merge(chain:,types:["::#{chain[:model]}::ActiveRecord_Relation"],verified:false)
      end
    end
    [paths,returns]
  end
end
