# frozen_string_literal: true

# Exercise the saved signature counts without running the app or inferring types.
require "minitest/autorun"
require "hegel"
require "tmpdir"
require_relative "own_results"

class SavedParametersTest < Minitest::Test
  include Hegel::Syntax::Methods

  def count(source, skeleton, results = "")
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p("#{root}/app")
      File.write("#{root}/app/order.rb", source)
      File.write("#{root}/app/other.rb", "class Other; def hidden(x); end; end")
      { sigfactory: skeleton, own_results: results }.each do |dir, text|
        FileUtils.mkdir_p("#{root}/sig/#{dir}")
        File.write("#{root}/sig/#{dir}/order.rbs", text)
      end
      OwnResults::SavedParameters.count(root, OwnResults::Source.new(root).defs, ["app/order.rb"])
    end
  end

  def test_only_explicit_slots_of_unique_checked_definitions_count
    result = count(<<~RUBY, <<~RBS, <<~OWN)
      class Order
        def find(x); end
        def self.find(x); end
        def load(*, **, &); end
        def empty; end
        def twice(x); end
        def twice(x); end
      end
      class Cart
        def find(x); end
      end
    RUBY
      class ::Order
        def find: (Integer) ?{ () -> untyped } -> untyped
        def load: (*String, **Integer) ?{ (?) -> String } -> void
      end
      class Cart
        def find: (Array[untyped]) -> String
      end
    RBS
      class Order
        def self.find: (String) -> String
      end
    OWN
    assert_equal({ total: 4, typed: 2, untyped: 2, missing: 0 }, result[:definitions])
    assert_equal({ total: 6, typed: 4, untyped: 2, missing: 0 }, result[:slots])
  end

  def test_missing_signatures_keep_their_denominators
    result = count(<<~RUBY, <<~RBS, "class Order\n def save: (String) -> void\nend")
      class Order
        def send_to(...); end
        def price(x); end
        def save(x); end
        def list(a:, b:); end
        def erase(x); end
        def add(x = nil); end
      end
    RUBY
      class Order
        def price: (String) -> Integer
                 | (Integer) -> Integer
        def save: (String) -> void
        def list: (a: Integer, c: String) -> void
        def add: (Integer) -> void
      end
      class Cart
        def erase: (String) -> void
      end
    RBS
    assert_equal({ forward: 1, overload: 1, ambiguous: 1, shape: 2, absent: 1 }, result[:missing_definitions])
    assert_equal 6, result[:definitions][:missing]
    assert_equal 7, result[:slots][:missing]
    assert_equal 7, result[:slots][:total]
  end

  def test_keywords_can_move_and_a_trailing_parameter_keeps_its_position
    result = count("class Order; def add(a, *more, last, x:, y: nil); end; end",
                   "class Order\n def add: (String, *Integer, String, ?y: bool, x: Integer) -> void\nend")
    assert_equal 5, result[:slots][:typed]
    assert_equal 1, result[:definitions][:typed]
  end

  def test_nested_unknowns_do_not_change_the_other_slots
    Hegel.test(test_cases: 25, seed: 17) do |tc|
      depth = tc.draw(integers(min_value: 0, max_value: 12))
      leaf = tc.draw(integers(min_value: 0, max_value: 2))
      type = "Array[" * depth + ["String", "untyped", "^(?) -> String"][leaf] + "]" * depth
      result = count("class Order; def pack(x, y); end; end",
                     "class Order\n def pack: (Integer, #{type}) -> void\nend")
      assert_equal leaf.zero? ? 2 : 1, result[:slots][:typed]
      assert_equal leaf.zero? ? 1 : 0, result[:definitions][:typed]
    end
  end
end
