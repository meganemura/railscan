# frozen_string_literal: true

# Each way of passing keys to find has its own result. The exact
# scalar key type comes from the model, never from this test.
require "test_helper"
require "hegel"
require "sigfactory/contracts"

class FindKeysTest < Minitest::Test
  include Hegel::Syntax::Methods

  def test_the_receivers_keep_only_the_results_their_bodies_prove
    contracts = Sigfactory::Contracts.shipped.select { _1.name.start_with?("activerecord/record_finders: ") }
    files = Sigfactory::Signatures.of(Shop.facts, Shop.declarations, Shop.outlines, contracts)
    changed = Shop.facts.bodies.map { |b| b.key == "ActiveRecord::FinderMethods#find_with_ids@0" ? b.with(digest: "0" * 64) : b }
    broken = Sigfactory::Signatures.of(Shop.facts.with(bodies: changed), Shop.declarations, Shop.outlines, contracts)
    Hegel.test(test_cases: 16, seed: 74) do |tc|
      model = tc.draw(sampled_from(Shop.facts.models.map(&:name)))
      path = Sigfactory::Signatures.path_of(model)
      lines = files.fetch(path).scan(/def (?:self\.)?find: [^\n]*(?:\n +\| [^\n]*)*/).flat_map(&:lines)
      assert_equal 3, lines.grep(/def (?:self\.)?find: .* id\) -> ::#{model}$/).size
      assert_equal 2, lines.grep(/ ids\) -> ::Array\[::#{model}\]$/).size
      assert_equal 1, lines.grep(/ ids\) -> untyped$/).size
      assert_equal 3, lines.grep(/\| \((.+), \1, \*\1\) -> untyped$/).size
      assert_equal 3, broken.fetch(path).lines.grep(/def (?:self\.)?find: .* -> untyped$/).size
    end
  end
end
