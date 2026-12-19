# frozen_string_literal: true

# An independent full solve is the oracle after each edit, including
# creation of an absent target and splitting a previously grounded cycle.
require "minitest/autorun"
require "hegel"
require_relative "incremental_graph"

class IncrementalGraphTest < Minitest::Test
  include Hegel::Syntax::Methods
  G = Inference::IncrementalGraph

  def eq(values, *deps) = Inference::Equation.new(values, deps, [])

  def test_retraction_split_join_and_restore
    rows = { a: eq([], :b), b: eq(["String"], :a), root: eq([], :a, :other), other: eq(["nil"]) }
    g = G.new(rows)
    saved = g.snapshot
    assert_equal Set["String", "nil"], saved[:root].values
    assert_equal Set[:a, :b, :root], g.replace(b: eq([], :a)).to_set
    refute g.fetch(:root).settled?
    assert_empty g.fetch(:a).values
    assert_same saved[:other], g.fetch(:other)
    assert_equal Set["String", "nil"], saved[:root].values
    g.replace(b: eq([], :external))
    assert_equal Set[[:missing, :external]], g.fetch(:root).gaps
    g.replace(external: eq(["Integer"]))
    assert_equal Set["Integer", "nil"], g.fetch(:root).values
    g.replace(external: nil, b: rows[:b])
    assert_equal saved, g.snapshot
    assert_empty g.replace(rows)
  end

  def test_no_aliases_or_partial_commit
    name = +"leaf"
    key = [name, "digest"]
    deps = [key, key]
    row = Inference::Equation.new([], deps, [])
    graph = G.new(root: row, key => eq(["String"]))
    name.replace("different")
    deps.clear
    assert_equal Set["String"], graph.fetch(:root).values
    assert_raises(ArgumentError) { graph.replace(root: nil, other: Object.new) }
    assert_equal Set["String"], graph.fetch(:root).values
    graph.replace(["leaf", "digest"] => nil)
    refute graph.fetch(:root).settled?
  end

  def test_omissions_in_a_complete_snapshot_delete_old_facts
    rows = { label: eq([], :leaf), leaf: eq(["String"]), cost: eq(["Integer"]) }
    graph = G.new(rows)
    changed = graph.reconcile(rows.except(:leaf))
    assert_equal Set[:label, :leaf], changed.to_set
    refute graph.fetch(:label).settled?
    assert_raises(FrozenError) { graph.fetch(:label).gaps.first << :overwrite }
    assert_raises(ArgumentError) { graph.replace(leaf: Inference::Equation.new(["String"], [], nil)) }
    graph.reconcile(rows)
    assert_equal Inference::ResultGraph.new(rows).solve, graph.snapshot
  end

  def test_arbitrary_edits_equal_rebuilding
    Hegel.test(test_cases: 80, seed: 97) do |tc|
      pick = ->(max) { tc.draw(integers(min_value: 0, max_value: max)) }
      rows = {}
      graph = G.new(rows)
      20.times do
        edits = Array.new(1 + pick[2]) do
          key = pick[7]
          row = case pick[4]
                when 0 then nil
                when 1 then eq([key])
                when 2 then Inference::Equation.new([], [pick[7]], [[:outside, key]])
                else eq([], pick[7], pick[7])
                end
          [key, row]
        end.to_h
        rows.merge!(edits).compact!
        pick[1].zero? ? graph.replace(edits) : graph.reconcile(rows)
        assert_equal Inference::ResultGraph.new(rows).solve, graph.snapshot
      end
    end
  end
end
