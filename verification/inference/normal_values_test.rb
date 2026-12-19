# frozen_string_literal: true

# Check the same fixture before and after inference. The synthetic class
# has no overrides until a counterexample explicitly introduces one.
require "minitest/autorun"
require "tmpdir"
require "open3"
require "json"
require_relative "normal_values"

class NormalValuesTest < Minitest::Test
  SOURCE = <<~SRC
    class Cart
      def left(x)
        x ? "ok" : right(x)
      end
      def right(x)
        x ? left(x) : nil
      end
      def label(x)
        left(x)
      end
      def count(x)
        label(x)&.size
      end
    end
  SRC
  CLOSED = %w[::Cart#left ::Cart#right].freeze

  def results(file, source: SOURCE, closed: CLOSED, contextual: true)
    rows = Inference::NormalValues.new(source, file, closed: closed).equations(contextual: contextual)
    Inference::ResultGraph.new(rows).solve.select { |slot, _| slot.is_a?(String) }
  end

  def check(dir, types)
    defs = %w[left right label count].map do |name|
      type = types["::Cart##{name}"]
      result = type&.settled? ? "(#{type.values.sort.join(" | ")})" : "untyped"
      "  def #{name}: (untyped) -> #{result}"
    end
    File.write("#{dir}/sig/cart.rbs", "class Cart\n#{defs.join("\n")}\nend\n")
    output, status = Open3.capture2e("scarp", "check", "--format=json", "--calls", "--output=calls.json", chdir: dir)
    assert status.success?, output
    JSON.parse(File.read("#{dir}/calls.json")).fetch("files").find { _1["path"] == "app/cart.rb" }
  end

  def test_cycle_and_retraction
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/sig")
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/app/cart.rb", SOURCE)
      File.write("#{dir}/Steepfile", "target :shop do\n  signature 'sig'\n  check 'app'\nend\n")
      before = check(dir, {})
      assert_empty before["diagnostics"]
      refute results(before, closed: []).values.any?(&:settled?)
      solved = results(before)
      assert_equal %w[::Cart#label ::Cart#left ::Cart#right], solved.select { _2.settled? }.keys.sort
      assert_equal Set["::String", "nil"], solved.fetch("::Cart#label").values
      assert_equal solved, results(before, contextual: false)
      # Both public entries have two possible inputs, but the edge to
      # right is taken only for a falsey argument, and vice versa.
      split = SOURCE.sub('x ? left(x) : nil', 'x ? 1234567 : nil')
      File.write("#{dir}/app/cart.rb", split)
      fresh = check(dir, {})
      assert_equal Set["::String", "::Integer", "nil"], results(fresh, source: split, contextual: false)["::Cart#left"].values
      assert_equal Set["::String", "nil"], results(fresh, source: split)["::Cart#left"].values
      assert_equal Set["::Integer", "nil"], results(fresh, source: split)["::Cart#right"].values
      File.write("#{dir}/app/cart.rb", SOURCE)
      after = check(dir, solved)
      assert_equal before["diagnostics"], after["diagnostics"]
      assert_equal solved, results(after)
      assert_equal 4, before["stats"]["typed_calls"]
      assert_equal 5, after["stats"]["typed_calls"]
      assert_equal ["::String#size"], after["calls"].find { _1["method_name"] == "size" }["method_decls"]
      changed = SOURCE.sub("left(x) : nil", "left(x) : x")
      refute results(before, source: changed).values.any?(&:settled?)
      duplicate = SOURCE.sub(/end\n\z/, "def right(x) = 1\nend\n")
      refute results(before, source: duplicate).values.any?(&:settled?)
      refute results(before.merge("calls" => before["calls"] * 2)).values.any?(&:settled?)
      partial = results(before, closed: CLOSED.take(1))
      refute partial["::Cart#left"].settled?
      refute partial["::Cart#label"].settled?
      # The body of right calls left only with a truthy argument. That
      # path cannot call back into the possibly overridden right.
      assert partial["::Cart#right"].settled?
    end
  end

  def test_a_singleton_override_invalidates_the_closed_world
    cart = Module.new.module_eval(SOURCE + "\nCart.new")
    assert_nil cart.label(false)
    def cart.right(_) = 17
    assert_equal 17, cart.label(false)
  end
end
