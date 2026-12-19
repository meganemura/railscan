# frozen_string_literal: true
require "json"
require "digest"
require "prism"
require "rbs"
module TableExits
  module_function

  def derive(fn, cls)
    return unless !fn.receiver && Prism::StatementsNode === fn.body && fn.body.body.one?
    call = fn.body.body.first
    return unless Prism::CallNode === call && !call.block && !call.safe_navigation? &&
      [:fetch,:[]].include?(call.name) && Prism::ConstantReadNode === call.receiver
    args = call.arguments&.arguments
    return unless args && (args.one? || (args.size == 2 && call.name == :fetch)) &&
      [Prism::InstanceVariableReadNode,Prism::LocalVariableReadNode].include?(args.first.class)
    writes = cls.body.body.grep(Prism::ConstantWriteNode).select { _1.name == call.receiver.name }
    return unless writes.one?
    freeze = writes.first.value
    return unless Prism::CallNode === freeze && freeze.name == :freeze && !freeze.block && !freeze.arguments &&
      Prism::HashNode === freeze.receiver
    pairs = freeze.receiver.elements
    return unless pairs.any? && pairs.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
    values = pairs.map(&:value) + args.drop(1)
    return unless values.all? { Prism::SymbolNode === _1 && /\A[a-z][a-z0-9_]*\z/.match?(_1.unescaped) }
    exits = values.map { ":" + _1.unescaped }.uniq.sort
    exits << "nil" if call.name == :[]
    ["(" + exits.join(" | ") + ")", {constant:call.receiver.name, line:writes.first.location.start_line,
      lookup:call.name, fallback:args[1]&.slice, exits:,
      premise:"stable constant and standard frozen Hash literal; missing fetch without fallback raises; unknown keys retained"}]
  end
end
if $PROGRAM_NAME == __FILE__
  require_relative "exit_ledger"
  ExitLedger.run(ARGV, "app/models/") { |fn, cls| TableExits.derive(fn, cls) }
end
