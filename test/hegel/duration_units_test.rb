# frozen_string_literal: true

# Both spellings depend on the same factory. A changed alias or a
# subclass override can invalidate just one spelling.
require "test_helper"
require "hegel"
require "sigfactory/contracts"

class DurationUnitsTest < Minitest::Test
  include Hegel::Syntax::Methods

  def signatures(facts)
    Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines, Sigfactory::Contracts.shipped)
  end

  def test_a_factory_change_withholds_both_spellings
    units = %w[hours days weeks months years]
    before = signatures(Shop.facts)
    changed = units.to_h do |unit|
      rows = Shop.facts.bodies.map do |body|
        body.key == "ActiveSupport::Duration::<<self##{unit}@0" ? body.with(digest: "0" * 64) : body
      end
      [unit, signatures(Shop.facts.with(bodies: rows))]
    end
    Hegel.test(test_cases: 25, seed: 42) do |tc|
      unit = tc.draw(sampled_from(units))
      other = tc.draw(sampled_from(units))
      file = %w[months years].include?(unit) ? "integer.rbs" : "numeric.rbs"
      [unit, unit.chop].each do |name|
        assert_includes before.fetch(file), "def #{name}: () -> ::ActiveSupport::Duration"
        assert_equal other != unit, changed.fetch(other).fetch(file).include?("def #{name}: () -> ::ActiveSupport::Duration")
      end
    end
  end

  def test_an_override_withholds_the_alias
    answers = Shop.facts.typed_methods.map do |answer|
      next answer unless answer.owner == "Numeric" && answer.name == "hour"

      answer.with(ahead: [Sigfactory::Facts::Ahead.new(name: nil, kind: "class")])
    end
    facts = Shop.facts.with(typed_methods: answers)
    numeric = signatures(facts).fetch("numeric.rbs")
    refute_includes numeric, "def hour: () -> ::ActiveSupport::Duration"
    assert_includes numeric, "def hours: () -> ::ActiveSupport::Duration"
    reasons = Sigfactory::Signatures.untyped(facts, Shop.declarations, Shop.outlines, Sigfactory::Contracts.shipped)
    assert reasons.any? { |owner, entry| owner == "Numeric" && entry.subject == "method hour" && entry.reason.include?("ahead") }
  end
end
