# frozen_string_literal: true

require "minitest/autorun"
require "scarp"
require_relative "formal_batch"

class FormalBatchTest < Minitest::Test
  def test_library_reopening_is_not_independent_checker_evidence
    Dir.mktmpdir do |root|
      File.write("#{root}/Steepfile", "target :app do\n disable_collection\n check '.'\nend\n")
      File.write("#{root}/override.rb", "class Integer; def abs = :outside; end")
      snapshot = SourceSnapshot.new(root, ["Steepfile"])
      project = FormalProject.new(root, [], snapshot)
      error = assert_raises(RuntimeError) { project.calls }
      assert_equal "library contract may be replaced", error.message
    end
  end

  def test_cycle_and_unknown_inputs
    rows = { "a" => [:literal], "b" => ["a", "a"], "c" => ["b", :gap],
             "d" => ["e", :literal], "e" => ["d"], "nil" => [] }
    assert_equal %w[a b], FormalBatch.solve(rows, %w[a d])
    assert_empty FormalBatch.solve(rows, [])
    assert_empty FormalBatch.solve(rows.merge("a" => [:gap]), %w[a])
  end

  def test_unverified_proposal_is_not_a_seed_for_the_next_run
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p("#{root}/sig/own_results")
      File.write("#{root}/Steepfile", "target :app do\n disable_collection\n check 'chain.rb'\n signature 'sig'\nend\n")
      own = "#{root}/sig/own_results/results.rbs"
      original = "class ::Chain\n  def start: () -> untyped\n  private def step: (untyped value) -> untyped\nend\n"
      File.write(own, original)
      path = "#{root}/chain.rb"
      File.write(path, "class Chain; def start = step(1); private; def step(value) = value; end")
      snapshot = SourceSnapshot.new(root, ["Steepfile"])
      File.write(path, File.read(path).sub("step(1)", "step(2)"))
      methods = [Sigfactory::Parameters::Method.new(owner: "::Chain", name: "step", callers: ["::Chain"], open: nil,
        parameters: [Sigfactory::Facts::Parameter.new(kind: "req", name: "value")])]
      error = assert_raises(RuntimeError) do
        FormalBatch.run(root, methods, snapshot, Sigfactory::ScarpProject.new(root))
      end
      assert_equal "source mismatch", error.message
      assert_equal original, File.read(own)
      result = FormalBatch.run(root, methods, SourceSnapshot.new(root, ["Steepfile"]), Sigfactory::ScarpProject.new(root))
      assert_equal "confirmed", result[:status]
      assert_includes File.read(own), "::Integer value"
    end
  end
end
