# frozen_string_literal: true

# Compare the component solver to independent reachability on small graphs.
require "minitest/autorun"
require "hegel"
require_relative "result_graph"

class ResultGraphTest < Minitest::Test
  include Hegel::Syntax::Methods

  def eq(values = [], deps = [], gaps = []) = Inference::Equation.new(values, deps, gaps)

  def test_retract_a_whole_component_without_losing_an_independent_answer
    rows = { "a" => eq(["nil"], ["b"]), "b" => eq(["String"], ["a"]),
             "caller" => eq([], ["a"]), "other" => eq(["Integer"]) }
    solver = Inference::ResultGraph.new(rows)
    before = solver.solve
    assert_equal Set["nil", "String"], before["caller"].values
    assert before["caller"].settled?
    rows["b"] = eq([], ["a", "unseen"])
    changed = solver.solve
    %w[a b caller].each do |slot|
      refute changed[slot].settled?
      assert_equal Set[[:missing, "unseen"]], changed[slot].gaps
    end
    assert_equal before["other"], changed["other"]
    rows["b"] = eq([], ["a"])
    assert_equal Set["nil"], solver.solve["caller"].values
    rows["a"] = eq([], ["b"])
    refute solver.solve["caller"].settled?
  end

  def test_deep_chain
    rows = 10_000.times.to_h { |i| [i, eq([], [i + 1])] }
    rows[10_000] = eq(["String"])
    assert_equal Set["String"], Inference::ResultGraph.new(rows).solve[0].values
  end

  def test_reachable_evidence_and_unknowns_are_preserved
    Hegel.test(test_cases: 100, seed: 19) do |tc|
      n = tc.draw(integers(min_value: 1, max_value: 10))
      rows = n.times.to_h do |i|
        deps = Array.new(2) { tc.draw(integers(min_value: 0, max_value: n - 1)) }
        gap = tc.draw(integers(min_value: 0, max_value: 4)).zero?
        [i, eq([i], deps, gap ? [[:external, i]] : [])]
      end
      actual = Inference::ResultGraph.new(rows).solve
      rows.each_key do |root|
        reachable = Set[root]
        n.times { reachable.merge(reachable.flat_map { rows.fetch(_1).dependencies }) }
        assert_equal reachable, actual[root].values
        assert_equal reachable.flat_map { rows.fetch(_1).gaps }.to_set, actual[root].gaps
      end
    end
  end
end
