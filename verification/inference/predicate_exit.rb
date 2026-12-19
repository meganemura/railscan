# frozen_string_literal: true
require_relative "exit_ledger"

module PredicateExit
  module_function

  def proof(node)
    if Prism::AndNode === node || Prism::OrNode === node
      left = proof(node.left)
      right = proof(node.right)
      return left && right && left + right
    end
    return unless Prism::CallNode === node && node.receiver && !node.arguments && !node.block &&
      !node.safe_navigation? && [:present?, :blank?, :nil?].include?(node.name)
    return if node.receiver.breadth_first_search { |n| Prism::ReturnNode === n || Prism::YieldNode === n ||
      Prism::BreakNode === n || Prism::DefNode === n || Prism::RescueModifierNode === n }
    [{name:node.name, line:node.location.start_line, receiver:node.receiver.type}]
  end

  def derive(fn)
    return unless !fn.receiver && Prism::StatementsNode === fn.body && fn.body.body.one?
    return if fn.parameters&.breadth_first_search { Prism::ReturnNode === _1 }
    calls = proof(fn.body.body.first)
    return unless calls
    ["bool", {calls:, premise:"normal exit, standard Ruby nil? and Rails present?/blank? returning booleans; no overridden predicates or nonlocal returns"}]
  end
end

if $PROGRAM_NAME == __FILE__
  ExitLedger.run(ARGV,"app/",scope:[Prism::ModuleNode,Prism::ClassNode]) { |fn| PredicateExit.derive(fn) }
end
