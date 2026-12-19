# frozen_string_literal: true
# Only contracts the existing writer accepts in this boot may supply
# gateway edges. Dispatch coverage remains an independent obligation.
require "digest"
require "json"
require_relative "gateway_coverage"
require_relative "gateway_axioms"
module GatewayBoot
  module_function

  class Table < Hash
    attr_accessor :coverage, :axioms
  end

  def table(facts, declarations, direct_lookup: nil)
    writer = Sigfactory::Signatures::Writer.new(facts, declarations, [], Sigfactory::Contracts.shipped)
    rows = (facts.typed_methods || []).group_by { [_1.owner,_1.name] }
    result = Table.new
    result.axioms = GatewayAxioms.index(Sigfactory::Contracts.shipped)
    result.coverage = GatewayCoverage.new(facts,writer)
    result.coverage.lookup = direct_lookup
    rows.filter_map do |(owner,name), answers|
      next unless answers.one? && answers.first.state == "defined"
      unless answers.first.ahead.empty?
        next unless direct_lookup && answers.first.ahead.all? { _1.kind == "class" && _1.name && direct_lookup.key?(_1.name) }
        result.coverage.record(owner,name,answers.first.ahead.map(&:name))
      end
      method = Sigfactory::Facts::Method.new(name:,singleton:false,visibility:"public",parameters:[])
      type = writer.contract_type(owner,method)
      next unless type
      [["::#{owner}", name.to_sym], type]
    end.to_h.then { result.merge!(_1) }
  end

  def getters(table)
    possible = table.select { |_,type| type.match?(/\A\(\) -> (?:::[A-Z]\w*)+\z/) }
    possible.keys.group_by(&:last).filter_map { |name,keys| [name,keys.first.first] if keys.one? }.to_h
  end

  # Project only across positional domains that accept every value.
  # A variadic signature still has a minimum arity.
  def positional_result(m,count)
    f = m.type
    return unless m.type_params.empty? && !m.block && RBS::Types::Function === f
    return unless f.required_keywords.empty? && f.trailing_positionals.empty?
    return if count < f.required_positionals.size
    slots = f.required_positionals + f.optional_positionals
    return if !f.rest_positionals && count > slots.size
    return unless [*slots,f.rest_positionals].compact.all? { RBS::Types::Bases::Any === _1.type }
    type = f.return_type.to_s
    type if type.match?(/\A(?:::[A-Z]\w*)+\z/)
  end

  def direct(table,selector)
    return unless table
    keys = table.keys.select { |owner,name| name == selector && !owner.include?("<<") }
    keys.first.first if keys.one?
  end

  def matches?(table,owner,name,methods)
    contract = table[[owner,name]] or return false
    methods.one? && RBS::Parser.parse_method_type(contract).to_s == methods.first.to_s
  end
end
