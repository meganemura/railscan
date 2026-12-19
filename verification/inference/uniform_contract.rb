# frozen_string_literal: true
require_relative "uniform_exit"
require_relative "format_proof"

module UniformContract
  module_function

  # Sufficient input coverage. A Ruby method without keyword parameters
  # receives a nonempty keyword list as one final positional Hash.
  def covers?(sig, site)
    mt = RBS::Parser.parse_method_type(sig)
    return false if mt.block&.required || !mt.type_params.empty?
    t = mt.type
    return false unless RBS::Types::Function === t && t.trailing_positionals.empty?
    keys = site.fetch(:keywords).map(&:to_sym)
    n = site.fetch(:positionals)
    if t.required_keywords.empty? && t.optional_keywords.empty? && !t.rest_keywords
      n += 1 unless keys.empty?
    else
      return false unless (t.required_keywords.keys - keys).empty?
      return false unless keys.all? do |k|
        p = t.required_keywords[k] || t.optional_keywords[k] || t.rest_keywords
        RBS::Types::Bases::Any === p&.type
      end
    end
    return false if n < t.required_positionals.size
    slots = t.required_positionals + t.optional_positionals
    n.times.all? { |i| RBS::Types::Bases::Any === (slots[i] || t.rest_positionals)&.type }
  end

  def derive(builder, owners, row)
    return unless row && owners.any?
    defs = owners.uniq.map { FormatProof.read(builder,_1,row.fetch(:send)) }
    return unless defs.all? do |group|
      row.fetch(:sites).all? { |site| group.any? { |d| covers?(d.fetch(:signature),site) } }
    end
    types = defs.flatten.map { _1[:result] }.uniq
    return unless types.one? && (%w[true false].include?(types.first) || /\A(?:::[A-Z]\w*)+\z/.match?(types.first))
    {status: :conditional, result:types.first, declarations:defs, evidence:row,
     premises:"complete dispatch and truthful contracts, unchanged source and boot, ordinary Ruby control flow"}
  rescue StandardError => e
    {status: :unread, reason:e.class.name}
  end
end
