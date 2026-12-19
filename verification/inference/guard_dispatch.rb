# frozen_string_literal: true

module GuardDispatch
  module_function

  # On this arm the receiver is an instance of a model. It cannot be a
  # class object dispatching to the unrelated singleton method.
  def exclude(row,op,hit,models,rows)
    return unless Prism::LocalVariableReadNode === op.receiver && CountRegion.ordinary?(op)
    body = row[:node].body
    return unless Prism::StatementsNode === body
    branch = body.body.find { Prism::IfNode === _1 && _1.statements&.body&.first.equal?(op) }
    return unless branch
    test = branch.predicate
    return unless CountRegion.ordinary?(test) && test.name == :is_a? &&
      Prism::LocalVariableReadNode === test.receiver && test.receiver.name == op.receiver.name &&
      test.arguments&.arguments&.one? && Prism::ConstantReadNode === test.arguments.arguments.first
    model = "::#{test.arguments.arguments.first.name}"
    return unless models.one? { _1 == model }
    return unless op.arguments&.arguments&.all? { |n| [Prism::NilNode,Prism::IntegerNode,Prism::StringNode,Prism::SymbolNode].include?(n.class) }
    defs = rows.select { _1[:key] == [model,:instance,op.name] }
    return unless defs.one? && defs.first[:member]
    return unless hit[1..2] == ["untyped",nil] || hit[1..2] == ["typed",["#{model}##{op.name}"]]
    {test:test.slice,guard_offset:test.location.start_offset,model:,target:defs.first.values_at(:path,:sha,:site),
      requires:"standard is_a? and constant lookup; no hidden rebinding; instance dispatch disjoint from singleton"}
  end
end
