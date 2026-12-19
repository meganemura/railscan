# frozen_string_literal: true

require "minitest/autorun"
require_relative "export_kernel"

class ExportKernelTest < Minitest::Test
  def test_every_three_slot_relation_against_all_subsets
    slots = (0..2).to_a
    subsets = (0...8).map { |mask| slots.select { mask[_1] == 1 } }
    subsets.repeated_permutation(3) do |edges|
      rows = slots.to_h { |s| [s, Inference::Equation.new(["T"], edges[s], [])] }
      subsets.each do |valid|
        proofs = valid.to_h { [_1, Set["T"]] }
        actual = Inference::ExportKernel.select(rows, proofs)
        best = subsets.select do |set|
          (set - valid).empty? && set.all? { |s| (edges[s] - set).empty? }
        end.flatten.uniq.sort
        assert_equal best, actual.claims.keys.sort
        assert_equal slots - best, actual.blocked_by.keys.sort
      end
    end
  end

  def test_exclusion_is_transitive_and_reversible
    rows = { a: [[:b], ["T"]], b: [[:a], []], c: [[:d], ["T"]], d: [[:c], []],
             e: [[:a, :c], []], f: [[:e], []], g: [[:absent], ["T"]], h: [[:h], []] }
    rows.transform_values! { |deps, values| Inference::Equation.new(values, deps, []) }
    confirmed = rows.to_h { |s, _| [s, Set["T"]] }
    restored = Inference::ExportKernel.select(rows, confirmed)
    assert_equal %i[a b c d e f], restored.claims.keys.sort
    mismatch = Inference::ExportKernel.select(rows, confirmed.merge(d: Set["T", "nil"]))
    assert_equal %i[a b], mismatch.claims.keys.sort
    assert_equal [:depends_on, :e], mismatch.blocked_by.fetch(:f)
    rows[:d].gaps << :outside
    assert_equal %i[a b], Inference::ExportKernel.select(rows, confirmed).claims.keys.sort
    rows[:d].gaps.clear
    assert_equal restored, Inference::ExportKernel.select(rows, confirmed)
  end
end
