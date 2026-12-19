# frozen_string_literal: true
require "prism"
require "digest"
require "rbs"
require_relative "controller_literals"

# Retain each positional column across fresh row literals. A guarded
# escape leaves both the ordinary receiver result and the jump value.
module TupleEscape
  module_function
  def derive(fn)
    return unless Prism::StatementsNode === fn.body
    call = fn.body.body.last
    return unless Prism::CallNode === call && call.name == :each && !call.arguments &&
      Prism::ArrayNode === call.receiver && !call.receiver.elements.empty?
    block = call.block
    return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters &&
      block.parameters.locals.empty? && Prism::StatementsNode === block.body
    args = block.parameters.parameters
    return unless args && args.requireds.size >= 2 && args.requireds == args.compact_child_nodes &&
      args.requireds.all? { Prism::RequiredParameterNode === _1 }
    names = args.requireds.map(&:name)
    return unless names.uniq == names
    rows = call.receiver.elements.map do |row|
      return unless Prism::ArrayNode === row && row.elements.size == names.size
      row.elements.map { |cell| ControllerLiterals.literal(cell) or return }
    end
    columns = rows.transpose.map(&:uniq)
    types = columns.map { _1.join(" | ") }
    result = ["::Array[[#{types.join(", ")}]]"]
    nodes = [fn]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.any? do |n|
      !n.equal?(fn) && !n.equal?(block) && %i[def_node block_node lambda_node class_node module_node
        while_node until_node for_node redo_node retry_node rescue_node ensure_node].include?(n.type)
    end
    guard = block.body.body.first
    return unless (Prism::IfNode === guard || Prism::UnlessNode === guard) && guard.statements&.body&.one?
    jump = guard.statements.body.first
    return unless Prism::BreakNode === jump && nodes.grep(Prism::BreakNode) == [jump]
    origins = []
    [jump,*nodes.grep(Prism::ReturnNode)].each do |exit_node|
      values = exit_node.arguments&.arguments || []
      return unless values.size <= 1
      value = values.empty? ? "nil" : ControllerLiterals.literal(values.first)
      return unless value
      origins << [exit_node.location.start_offset,exit_node.type,value]
      result << value
    end
    signature = "(#{result.uniq.join(" | ")})"
    RBS::Parser.parse_type(signature,require_eof:true)
    {source:Digest::SHA256.hexdigest(fn.slice),signature:,columns:names.zip(types).to_h,
      rows:call.receiver.elements.map { _1.location.start_offset },origins:,each:call.location.start_offset,
      verified:false,requires:"standard Array#each, fresh rows, no mutation through aliases or reflective access"}
  end
end
