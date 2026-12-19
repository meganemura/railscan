# frozen_string_literal: true
require_relative "permit_exit"

module RequestShapes
  extend self

  def request?(node)
    PermitExit.call?(node, :params) && !node.receiver && !node.arguments
  end

  def key(node)
    return unless PermitExit.call?(node, :[]) && request?(node.receiver)
    args = node.arguments&.arguments
    args.first.unescaped if args&.one? && Prism::SymbolNode === args.first
  end

  def derive(fn)
    return unless !fn.parameters && !fn.receiver && Prism::StatementsNode === fn.body && fn.body.body.one?
    node = fn.body.body.first
    if Prism::IfNode === node && !node.subsequent && node.statements&.body&.one?
      test = node.predicate
      return unless PermitExit.call?(test,:is_a?) && test.arguments&.arguments&.one?
      klass = test.arguments.arguments.first
      return unless Prism::ConstantReadNode === klass && [:String,:Integer,:Symbol].include?(klass.name)
      k = key(test.receiver)
      return unless k && key(node.statements.body.first) == k
      return ["::#{klass.name}?", {key:k, premise:"same request, stable lookup, core constant and is_a?, false arm nil"}]
    end
    return unless PermitExit.call?(node,:merge) && node.arguments&.arguments&.one?
    kw = node.arguments.arguments.first
    return unless Prism::KeywordHashNode === kw && kw.elements.all? { |e| Prism::AssocNode === e &&
      Prism::SymbolNode === e.key && Prism::InstanceVariableReadNode === e.value }
    conversion = node.receiver
    return unless PermitExit.call?(conversion,:to_h) && !conversion.arguments
    permit = conversion.receiver
    return unless PermitExit.call?(permit,:permit) && request?(permit.receiver) &&
      permit.arguments&.arguments&.all? { Prism::SymbolNode === _1 }
    ["::ActiveSupport::HashWithIndifferentAccess",
      {permitted:permit.arguments.arguments.map(&:unescaped), writes:kw.elements.map { [_1.key.unescaped,_1.value.name] },
       premise:"standard Rails Parameters.permit.to_h and indifferent merge on normal return; no value types inferred"}]
  end
end
if $PROGRAM_NAME == __FILE__
  require_relative "exit_ledger"
  ExitLedger.run(ARGV, "app/controllers/") { |fn, cls| RequestShapes.derive(fn) }
end
