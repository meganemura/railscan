# frozen_string_literal: true
require_relative "exit_union_audit"
require "minitest/autorun"
class ExitUnionAuditTest < Minitest::Test
  def test_distinct_owners
    need = ["::A::B","::Array[::String]"]
    assert ExitUnionAudit.compare(need,["Array[String] | A::B"])[:exact]
    mismatch = ExitUnionAudit.compare(need,["AB | Array[String]"])
    assert_equal ["A::B"],mismatch[:missing]
    assert_equal ["AB"],mismatch[:extra]
    refute ExitUnionAudit.compare(need,["Array[String]"])[:exact]
    assert_raises(RuntimeError) { ExitUnionAudit.compare(need,["untyped"]) }
  end
end
