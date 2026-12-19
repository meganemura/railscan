# frozen_string_literal: true
# Research overlay for e40a1218. Assume ordinary Array#each and
# Module#define_method, without yielding the fresh string to user code.
module FreshNames
  def literal_selectors(loop_node,bounded)
    super
    array = loop_node.receiver
    return unless Prism::ArrayNode === array && !array.elements.empty? && !loop_node.arguments
    return unless array.elements.all? { |n| Prism::StringNode === n && n.unescaped.ascii_only? }
    block = loop_node.block
    return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters
    params = block.parameters.parameters
    return unless params && params.compact_child_nodes.one? && block.parameters.locals.empty?
    param = params.requireds.first
    return unless Prism::RequiredParameterNode === param
    return unless Prism::StatementsNode === block.body && block.body.body.one?
    call = block.body.body.first
    return unless Prism::CallNode === call && !call.receiver && call.name == :define_method &&
      Prism::BlockNode === call.block && call.arguments&.arguments&.one?
    arg = call.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === arg && arg.depth.zero? && arg.name == param.name
    bounded[call.location.start_offset] = array.elements.map(&:unescaped)
  end
end
