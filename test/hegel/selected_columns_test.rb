# frozen_string_literal: true

# Selecting columns keeps a query even when the record loader changes.
# Only the block needs the records returned by that receiver's iterator.
require "test_helper"
require "hegel"
require "sigfactory/contracts"

class SelectedColumnTypesTest < Minitest::Test
  include Hegel::Syntax::Methods

  def test_the_block_depends_on_the_iterator_and_the_columns_do_not
    contracts = Sigfactory::Contracts.shipped.select { _1.name.start_with?("activerecord/selected_columns: ", "activerecord/relation_iteration: ") }
    variants = [nil, "ActiveRecord::Relation#load@0", "ActiveRecord::Associations::CollectionProxy#load_target@0", "ActiveRecord::QueryMethods#_select!@0"]
    results = variants.map do |key|
      bodies = Shop.facts.bodies.map { |b| b.key == key ? b.with(digest: "0" * 64) : b }
      Sigfactory::Signatures.of(Shop.facts.with(bodies: bodies), Shop.declarations, Shop.outlines, contracts)
    end
    Hegel.test(test_cases: 24, seed: 89) do |tc|
      model = tc.draw(sampled_from(Shop.facts.models.map(&:name)))
      path = Sigfactory::Signatures.path_of(model)
      queries = /def (?:self\.)?select: .* -> ::#{model}::ActiveRecord_Relation$/
      blocks = /def (?:self\.)?select: .*\n +\| \(\) \{ \(::#{model}\) -> boolish \} -> ::Array\[::#{model}\]/
      assert_equal [3, 3, 3, 0], results.map { _1.fetch(path).scan(queries).size }
      assert_equal [3, 1, 2, 0], results.map { _1.fetch(path).scan(blocks).size }
    end
  end
end
