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
end
