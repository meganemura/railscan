# frozen_string_literal: true

# Empty arrays need no concrete element type until a normal append.
# Do not infer non-emptiness, predicate truth, or total execution.
module PartitionInputs
  module_function

  def each_param(call)
    return unless Prism::CallNode === call && call.name == :each && !call.arguments &&
      !call.safe_navigation? && Prism::BlockNode === call.block
    params = call.block.parameters
    return unless Prism::BlockParametersNode === params && params.locals.empty? &&
      params.parameters&.compact_child_nodes&.one? && call.block.body&.body&.one?
    arg = params.parameters.requireds.first
    arg.name if Prism::RequiredParameterNode === arg
  end

  def guard?(node,arrays)
    case node
    when Prism::LocalVariableReadNode
      !arrays.include?(node.name)
    when Prism::CallNode
      !node.block && !node.attribute_write? && guard?(node.receiver,arrays) &&
        (node.arguments&.arguments || []).all? { guard?(_1,arrays) }
    else false
    end
  end

  def roots(row,reader,positions)
    body = row[:node].body
    return [] unless Prism::StatementsNode === body && body.body.length >= 5
    a,b,source,*rest = body.body
    arrays = [a,b].map do |n|
      return [] unless Prism::LocalVariableWriteNode === n && Prism::ArrayNode === n.value && n.value.elements.empty?
      n.name
    end
    return [] unless arrays.uniq.size == 2 && (item = each_param(source)) && !arrays.include?(item)
    recv = source.receiver
    return [] unless Prism::CallNode === recv && recv.name == reader && !recv.receiver && !recv.arguments && !recv.block
    return [] unless ArrayReader.reached?(positions,row[:path],recv,"#{row[:key].first}##{reader}")
    branch = source.block.body.body.first
    return [] unless Prism::IfNode === branch && Prism::ElseNode === branch.subsequent && guard?(branch.predicate,arrays)
    writes = [branch.statements,branch.subsequent.statements].map do |arm|
      return [] unless arm&.body&.one?
      push = arm.body.first
      return [] unless Prism::CallNode === push && push.name == :<< && !push.block && push.arguments&.arguments&.one?
      dst = push.receiver
      x = push.arguments.arguments.first
      return [] unless Prism::LocalVariableReadNode === dst && dst.depth == 1 &&
        Prism::LocalVariableReadNode === x && x.depth.zero? && x.name == item
      dst.name
    end
    return [] unless writes.sort == arrays.sort
    rest.take(2).map do |call|
      return [] unless each_param(call) && Prism::LocalVariableReadNode === call.receiver &&
        arrays.include?(call.receiver.name) && call.receiver.depth.zero?
      point = ArrayReader.block_site(row,call)
      return [] unless point
      point
    end
  end
end
