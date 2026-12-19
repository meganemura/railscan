# frozen_string_literal: true

require "minitest/autorun"
require_relative "result_graph"
require_relative "minimality"

class MinimalityTest < Minitest::Test
  E = Inference::Equation
  M = Inference::Minimality

  def test_no_cyclic_witness_and_no_omitted_or_open_dependency
    rows = { a: E.new([1], [:b], []), b: E.new([], [:a], []) }
    claims = { a: Set[1], b: Set[1] }
    proof = M.ranks(rows)
    assert M.valid?(rows, claims, proof)
    refute M.valid?(rows, claims, proof.merge([:b, 1] => 0))
    refute M.valid?(rows, claims, proof.merge([:a, 1] => 2))
    refute M.valid?(rows, { a: Set[1] }, proof)
    refute M.valid?(rows, { a: Set[1, 2], b: Set[1, 2] }, proof.merge([:a, 2] => 0, [:b, 2] => 1))
    refute M.valid?(rows.merge(b: E.new([], [:a], [:external])), claims, proof)
    refute M.valid?(rows.merge(b: E.new([2], [:a], [])), claims, proof)
  end

  def test_all_two_slot_equations_and_total_nonempty_claims
    candidates = [Set[1], Set[2], Set[1, 2]]
    choices = [[], [1], [2], [1, 2]].product([[], [:a], [:b], [:a, :b]], [[], [:open]])
    choices.repeated_permutation(2) do |left, right|
      rows = { a: E.new(*left), b: E.new(*right) }
      result = Inference::ResultGraph.new(rows).solve
      proof = M.ranks(rows)
      candidates.repeated_permutation(2) do |a, b|
        claims = { a: a, b: b }
        expected = result.all? { |name, row| row.settled? && row.values == claims.fetch(name) }
        assert_equal expected, M.valid?(rows, claims, proof)
      end
    end
  end
end
