# frozen_string_literal: true
require "prism"
require "digest"
require "rbs"

# The optional fallback may return an array even for a single argument.
# Only exclude it from normal returns if a later mandatory send cannot
# succeed on Array. Preserve the array in the fallback expression itself.
module GuardedFallback
  module_function
  def finder(node,op)
    return unless Prism::CallNode === node && node.name == op && !node.safe_navigation? && !node.block
    args = node.arguments&.arguments
    return unless args&.one? && !%i[splat_node forwarding_arguments_node].include?(args.first.type)
    recv = node.receiver
    if Prism::CallNode === recv
      return unless recv.name == :preload && !recv.block && !recv.safe_navigation?
      recv = recv.receiver
    end
    return unless Prism::ConstantReadNode === recv
    [recv.name,node.location.start_offset]
  end

  def local?(node,name)
    Prism::LocalVariableReadNode === node && node.depth.zero? && node.name == name
  end

  def shape(fn)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size == 4
    first,fallback,check,last = fn.body.body
    return unless Prism::LocalVariableWriteNode === first && local?(last,first.name)
    a = finder(first.value,:find_by) or return
    return unless [fallback,check].all? { Prism::IfNode === _1 && !_1.subsequent && _1.statements&.body&.any? }
    gate = fallback.predicate
    return unless Prism::CallNode === gate && gate.safe_navigation? && !gate.arguments && !gate.block &&
      Prism::InstanceVariableReadNode === gate.receiver
    assign = fallback.statements.body.first
    return unless fallback.statements.body.one? && Prism::LocalVariableOrWriteNode === assign &&
      assign.name == first.name && assign.depth.zero?
    b = finder(assign.value,:find) or return
    return unless a.first == b.first
    condition = check.predicate
    return unless Prism::AndNode === condition && Prism::InstanceVariableReadNode === condition.left &&
      condition.left.name == gate.receiver.name && local?(condition.right,first.name)
    use = check.statements.body.first
    return unless Prism::CallNode === use && local?(use.receiver,first.name) && !use.block && !use.safe_navigation?
    nodes = [fn.body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.any? do |n|
      next true if %i[return_node yield_node lambda_node block_node rescue_node ensure_node def_node].include?(n.type)
      next false unless n.respond_to?(:name)
      next true if n.name == gate.receiver.name && n.type.to_s.start_with?("instance_variable_") && !n.is_a?(Prism::InstanceVariableReadNode)
      n.name == first.name && n.type.to_s.start_with?("local_variable_") &&
        !n.equal?(first) && !n.equal?(assign) && !n.is_a?(Prism::LocalVariableReadNode)
    end
    {method:fn.name,digest:Digest::SHA256.hexdigest(fn.slice),model:a.first,initial:a.last,fallback:b.last,
      gate:gate.receiver.name,test:gate.name,send:use.name,position:use.location.start_offset}
  end

  def solve(fn,facts)
    site = shape(fn) or return
    return unless facts[:site] == site && facts[:finders] && facts[:dependencies]&.any?
    model = "::#{site[:model]}"
    array = "::Array[#{model}]"
    inputs = [model,"nil",array]
    excluded = %i[truthy_gate stable_receiver missing_on_array].all? { facts[_1] == true }
    outputs = excluded ? inputs - [array] : inputs
    type = outputs.join(" | ")
    RBS::Parser.parse_type(type,require_eof:true)
    {type:,inputs:,excluded:excluded ? [array] : [],site:,facts:,verified:false}
  end
end
