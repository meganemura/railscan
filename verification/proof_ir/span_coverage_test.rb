# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tmpdir"
require_relative "span_coverage"

class SpanCoverageTest < Minitest::Test
  def test_complete_disjoint_inventory
    lines = ["import SpanCoverage", "#print axioms Sigfactory.SpanCoverage.sound"]
    expected = [[4, 20], [20, 29], [40, 50]]
    verify = lambda do |required, supplied, ok|
      term = SpanCoverage.statement(50, required, supplied)
      lines << "example : #{term} = #{ok} := by decide +kernel"
    end
    verify.call(expected, expected.reverse, true)
    verify.call(expected, [], false)
    verify.call(expected, expected.drop(1), false)
    verify.call(expected, expected + [expected.first], false)
    verify.call(expected, [[4, 19], *expected.drop(1)], false)
    verify.call([], expected, false)
    [[[0, 0]], [[4, 2]], [[1, 9], [8, 10]], [[1, 51]], [[0, 3], [0, 3]]].each do |bad|
      verify.call(bad, bad, false)
    end
    assert_raises(RuntimeError) { SpanCoverage.spans([["0", 3]]) }
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "Files.lean"), lines.join("\n"))
      system("lean", "-o", File.join(dir, "SpanCoverage.olean"), "SpanCoverage.lean", chdir: __dir__, exception: true)
      output, status = Open3.capture2e({ "LEAN_PATH" => dir }, "lean", "Files.lean", chdir: dir)
      assert status.success?, output
      assert_includes output, "does not depend on any axioms"
    end
  end
end
