# frozen_string_literal: true
require_relative "array_context"

module ArrayGap
  module_function

  def solve(body,producer,boot,edge,sites)
    proof = ArrayContext.solve(body,producer,boot,edge,sites)
    return unless proof
    bind,write,assignment = body.body.each_cons(3).find do |_,stmt,_|
      Prism::MultiWriteNode === stmt && stmt.value.location.start_offset == edge[:range].first
    end
    return unless bind && Prism::LocalVariableWriteNode === assignment && !write.rest && write.rights.empty?
    return unless write.lefts.all? { Prism::LocalVariableTargetNode === _1 }
    names = write.lefts.map(&:name)
    return unless names.size == proof[:columns].size && names.uniq.size == names.size && !names.include?(bind.name)
    expr = assignment.value
    return unless binary?(expr,:/)
    difference = unwrap(expr.receiver)
    denominator = unwrap(expr.arguments.arguments.first)
    return unless binary?(difference,:-) && binary?(denominator,:+)
    arguments = [difference.receiver,difference.arguments.arguments.first]
    return unless arguments.all? { Prism::LocalVariableReadNode === _1 && names.include?(_1.name) }
    count = denominator.receiver
    increment = denominator.arguments.arguments.first
    return unless Prism::IntegerNode === increment && increment.value.positive?
    return unless Prism::CallNode === count && count.name == :count && !count.safe_navigation? &&
      !count.arguments && !count.block && Prism::LocalVariableReadNode === count.receiver &&
      count.receiver.name == bind.name && count.receiver.depth == bind.depth
    types = proof[:tuples].map do |tuple|
      operands = arguments.map { tuple[names.index(_1.name)] }
      return unless operands.all? { %w[::Integer ::Float].include?(_1) }
      operands.include?("::Float") ? "::Float" : "::Integer"
    end
    {alternatives:types,local:assignment.name,type:types.uniq.sort.join(" | "),range:[expr.location.start_offset,expr.location.end_offset],
      minimum_divisor:increment.value,proof:,verified:false,
      requires:"standard numeric / and -, Array#count, no singleton overrides after call"}
  end

  def binary?(node,op)
    Prism::CallNode === node && node.name == op && !node.block && !node.safe_navigation? &&
      node.arguments&.arguments&.one?
  end

  def unwrap(node)
    return node unless Prism::ParenthesesNode === node
    node.body.body.first if Prism::StatementsNode === node.body && node.body.body.one?
  end
end
