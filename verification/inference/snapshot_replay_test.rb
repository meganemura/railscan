# frozen_string_literal: true

require "minitest/autorun"
require_relative "snapshot_replay"

class SnapshotReplayTest < Minitest::Test
  def test_same_count_and_changed_evidence
    old = { "A" => ["observed", [1]], "B" => ["unloaded", []], "C" => ["observed", [2]] }
    now = { "A" => ["overridden", [{"owner" => "D"}]], "B" => ["observed", [3]], "C" => ["observed", [4]] }
    delta = Inference::SnapshotReplay.check(old, now, now)
    assert_equal ["A"], delta[:removed]
    assert_equal ["B"], delta[:added]
    assert_equal 6, delta[:touched].size
    stale = now.merge("C" => old["C"])
    assert_raises(RuntimeError) { Inference::SnapshotReplay.check(old, stale, now) }
    assert_raises(RuntimeError) { Inference::SnapshotReplay.check(old, now, now.except("A")) }
  end
end
