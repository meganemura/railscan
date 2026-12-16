# frozen_string_literal: true

# Check the result on each receiver when only the proxy's scope changes.
# An unrelated relation must keep its model and column names.
require "test_helper"
require "hegel"
require "sigfactory/contracts"

class QueryBuilderTypesTest < Minitest::Test
  include Hegel::Syntax::Methods

  def test_the_scope_matters_only_on_the_collection
    contracts = Sigfactory::Contracts.shipped.select { _1.name.start_with?("activerecord/query_builders: ") }
    bodies = Shop.facts.bodies.map { |b| b.key == "ActiveRecord::Associations::CollectionProxy#scope@0" ? b.with(digest: "0" * 64) : b }
    original, changed = [Shop.facts, Shop.facts.with(bodies: bodies)].map do |facts|
      Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines, contracts)
    end
    Hegel.test(test_cases: 24, seed: 65) do |tc|
      model = tc.draw(sampled_from(Shop.facts.models.map(&:name)))
      name = tc.draw(sampled_from(%w[includes preload eager_load joins left_outer_joins order reorder]))
      path = Sigfactory::Signatures.path_of(model)
      typed = /def (?:self\.)?#{name}: .* -> ::#{model}::ActiveRecord_Relation$/
      assert_equal 3, original.fetch(path).lines.grep(typed).size
      assert_equal 2, changed.fetch(path).lines.grep(typed).size
      proxy = changed.fetch(path).split("class ::#{model}::ActiveRecord_Associations_CollectionProxy ").fetch(1).split("\nend").first
      assert_match(/def #{name}: .* -> untyped$/, proxy)
    end
  end

  def test_each_query_checks_the_helper_that_takes_the_argument_list
    contracts = Sigfactory::Contracts.shipped.select { _1.name.start_with?("activerecord/query_builders: ") }
    Hegel.test(test_cases: 24, seed: 19) do |tc|
      name = tc.draw(sampled_from(%w[includes preload eager_load joins left_outer_joins order reorder]))
      key = "ActiveRecord::QueryMethods#_#{name}!@0"
      rows = contracts.select { _1.premises.any? { |p| p.key == key } }
      assert_equal 3, rows.size
      answer = Shop.facts.bodies.find { _1.key == key }
      assert_equal "unwritten", answer.state
      rows.each do |row|
        premise = row.premises.find { _1.key == key }
        assert_nil Sigfactory::Contracts.broken(premise, answer)
        body = answer.with(state: "active", digest: tc.draw(sampled_from(premise.bodies)))
        assert_nil Sigfactory::Contracts.broken(premise, body)
        assert_equal "changed", Sigfactory::Contracts.broken(premise, body.with(digest: "0" * 64)).state
      end
    end
  end

  def test_a_changed_initializer_withholds_the_chain_on_every_receiver
    contracts = Sigfactory::Contracts.shipped.select { _1.name.start_with?("activerecord/query_builders: ") }
    bodies = Shop.facts.bodies.map do |body|
      body.key == "ActiveRecord::QueryMethods::WhereChain#initialize@0" ? body.with(digest: "0" * 64) : body
    end
    original, changed = [Shop.facts, Shop.facts.with(bodies: bodies)].map do |facts|
      Sigfactory::Signatures.of(facts, Shop.declarations, Shop.outlines, contracts)
    end
    Hegel.test(test_cases: 24, seed: 53) do |tc|
      model = tc.draw(sampled_from(Shop.facts.models.map(&:name)))
      name = tc.draw(sampled_from(%w[associated missing not]))
      path = Sigfactory::Signatures.path_of(model)
      assert_equal 3, original.fetch(path).lines.grep(/def (?:self\.)?where: .*::_WhereChain/).size
      assert_equal 3, changed.fetch(path).lines.grep(/def (?:self\.)?where: .* -> untyped$/).size
      assert_match(/def #{name}: .* -> ::#{model}::ActiveRecord_Relation$/, original.fetch(path))
      assert_match(/def #{name}: .* -> untyped$/, changed.fetch(path))
    end
  end
end
