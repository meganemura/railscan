# frozen_string_literal: true
# rbs_inline: enabled

require_relative "core_gate"
require_relative "results"

module Sigfactory
  # Gates instance-variable types through an external proved Lean checker when
  # SIGFACTORY_CORE_IVAR=1 is enabled (default off).
  #
  # Responsibility: delegate checker execution and drop-only comparison to
  # `CoreGate` for `Results::Variable` items. Fails closed to untyped whenever
  # the checker is unavailable, exits non-zero, refuses a variable, or disagrees
  # with `rounds`.
  #
  # Boundary: does not depend on Lean at gem runtime and never ships Lean.
  module CoreIvar
    TYPE_MAP = CoreGate::TYPE_MAP

    # @rbs variables: Array[Results::Variable]
    # @rbs texts: Hash[String, String]
    #: (Array[Results::Variable], Hash[String, String]) -> Array[Results::Variable]
    def self.gate(variables, texts)
      return variables if variables.empty?

      checker = ENV["SIGFACTORY_CORE_CHECKER"]
      unless CoreGate.available?(checker)
        return refuse_all(variables, "core_ivar: checker unavailable (set SIGFACTORY_CORE_CHECKER)")
      end

      accepted = CoreGate.run_checker(checker.to_s, texts, rule: "ivar", item_key: "ivar")
      return refuse_all(variables, "core_ivar: checker failed") if accepted.nil?

      variables.map { |var| decide(var, accepted) }
    end

    # @rbs var: Results::Variable
    # @rbs accepted: Hash[[String, String], Array[String]?]
    #: (Results::Variable, Hash[[String, String], Array[String]?]) -> Results::Variable
    def self.decide(var, accepted)
      product = var.type
      # An untyped decision keeps its own reason: the checker cannot add a type.
      return var if product.nil?

      types = accepted[[var.owner.delete_prefix("::"), var.name]]
      reason = CoreGate.withdrawal_reason(product, types, prefix: "core_ivar")
      return var if reason.nil?

      var.with(type: nil, reason: reason)
    end

    # @rbs type: String
    #: (String) -> Array[String]
    def self.members(type)
      CoreGate.members(type)
    end

    # @rbs variables: Array[Results::Variable]
    # @rbs reason: String
    #: (Array[Results::Variable], String) -> Array[Results::Variable]
    def self.refuse_all(variables, reason)
      variables.map { _1.type.nil? ? _1 : _1.with(type: nil, reason: reason) }
    end

    # @rbs types: Array[String]
    #: (Array[String]) -> String?
    def self.map_types(types)
      CoreGate.map_types(types)
    end

    # @rbs checker: String
    # @rbs texts: Hash[String, String]
    #: (String, Hash[String, String]) -> Hash[[String, String], Array[String]?]?
    def self.run_checker(checker, texts)
      CoreGate.run_checker(checker, texts, rule: "ivar", item_key: "ivar")
    end
  end
end
