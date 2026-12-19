# frozen_string_literal: true
# rbs_inline: enabled

require_relative "core_gate"
require_relative "results"

module Sigfactory
  # Gates method return types through an external proved Lean checker when
  # SIGFACTORY_CORE_RESULTS=1 is enabled (default off).
  #
  # Responsibility: delegate checker execution and drop-only comparison to
  # `CoreGate` for `Results::Decision` items. Fails closed to untyped whenever
  # the checker is unavailable, exits non-zero, refuses a method, or disagrees
  # with `rounds`.
  #
  # Boundary: does not depend on Lean at gem runtime and never ships Lean.
  module CoreResults
    # @rbs decisions: Array[Results::Decision]
    # @rbs texts: Hash[String, String]
    #: (Array[Results::Decision], Hash[String, String]) -> Array[Results::Decision]
    def self.gate(decisions, texts)
      return decisions if decisions.empty?

      checker = ENV["SIGFACTORY_CORE_CHECKER"]
      unless CoreGate.available?(checker)
        return refuse_all(decisions, "core_results: checker unavailable (set SIGFACTORY_CORE_CHECKER)")
      end

      accepted = CoreGate.run_checker(checker.to_s, texts, rule: "result", item_key: "method")
      return refuse_all(decisions, "core_results: checker failed") if accepted.nil?

      decisions.map { |decision| decide(decision, accepted) }
    end

    # @rbs decision: Results::Decision
    # @rbs accepted: Hash[[String, String], Array[String]?]
    #: (Results::Decision, Hash[[String, String], Array[String]?]) -> Results::Decision
    def self.decide(decision, accepted)
      product = decision.type
      # An untyped decision keeps its own reason: the checker cannot add a type.
      return decision if product.nil?

      if decision.singleton
        return decision.with(type: nil, reason: "core_results: singleton methods not proved", pure: false)
      end

      types = accepted[[decision.owner.delete_prefix("::"), decision.name]]
      reason = CoreGate.withdrawal_reason(product, types, prefix: "core_results")
      return decision if reason.nil?

      decision.with(type: nil, reason: reason, pure: false)
    end

    # @rbs decisions: Array[Results::Decision]
    # @rbs reason: String
    #: (Array[Results::Decision], String) -> Array[Results::Decision]
    def self.refuse_all(decisions, reason)
      decisions.map { _1.type.nil? ? _1 : _1.with(type: nil, reason: reason, pure: false) }
    end
  end
end
