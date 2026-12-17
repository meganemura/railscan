# frozen_string_literal: true
# Check how return types are measured without booting an application.

require "minitest/autorun"
require "hegel"
require "tmpdir"
require_relative "own_results"

class OwnResultsRoundsTest < Minitest::Test
  include Hegel::Syntax::Methods

  # Keep the real run and its files. Only the checker and the sequence
  # of updates are under the test's control.
  def shop_run(updates, asked)
    worker = OwnResults.dup
    worker.define_singleton_method(:round) { |*| [updates.next, 0.0, asked, 0] }
    worker.define_singleton_method(:sh) do |_dir, *command|
      if command.first == "scarp"
        File.write(command.last.delete_prefix("--output="), '{"files":[]}')
      end
      ["", true]
    end
    worker
  end

  def test_only_a_round_without_changes_finishes_the_run
    Dir.mktmpdir do |root|
      app = "#{root}/shop"
      work = "#{root}/work"
      Dir.mkdir(app)
      [0, 1].each do |asked|
        steps = asked.zero? ? [0] : [1] * (OwnResults::ROUNDS - 1) + [0]
        capture_io { shop_run(steps.each, asked).run(app, work) }
        rounds = JSON.parse(File.read("#{work}/summary.json")).fetch("rounds")
        assert_equal steps, rounds.map { _1.fetch("wrote") }
      end
      error = assert_raises(RuntimeError) { shop_run([1].cycle, 1).run(app, work) }
      assert_match(/still changed/, error.message)
      %w[summary.json typed.json report.json calls-after.json check-after.jsonl].each do |name|
        refute File.exist?("#{work}/#{name}")
      end
    end
  end

  def test_the_first_quiet_round_ends_the_run
    Hegel.test(test_cases: 30, seed: 17) do |tc|
      count = tc.draw(integers(min_value: 0, max_value: OwnResults::ROUNDS - 1))
      changes = tc.draw(integers(min_value: 1, max_value: 50))
      steps = [changes] * count + [0]
      Dir.mktmpdir do |root|
        Dir.mkdir("#{root}/shop")
        capture_io { shop_run(steps.each, changes).run("#{root}/shop", "#{root}/work") }
        rounds = JSON.parse(File.read("#{root}/work/summary.json")).fetch("rounds")
        assert_equal steps, rounds.map { _1.fetch("wrote") }
      end
    end
  end

  def test_a_failed_check_cannot_supply_an_old_answer
    Dir.mktmpdir do |root|
      worker = OwnResults.dup
      worker.define_singleton_method(:sh) { |*| ["shop failed", false] }
      output = "#{root}/single.json"
      File.write(output, '{"files":[]}')
      error = assert_raises(RuntimeError) { worker.scarp(root, output) }
      assert_match(/shop failed/, error.message)
      refute File.exist?(output)
    end
  end
end
