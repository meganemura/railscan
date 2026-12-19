# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tmpdir"
require "rbs"
require_relative "replay"
require_relative "source_exits"

class MemberBytesTest < Minitest::Test
  def test_actual_reader_and_corrupt_members
    lines = ["import MemberBytes", "open Sigfactory.SourceExits", "#print axioms machineMember"]
    ["def cast(item)\n  item\nend", "def a; true; end", "def b; self end",
     "def f(unused)\n  nil\nend", "def c?; false; end"].each do |source|
      row = SourceExits.rows(source, members: true).fetch(0)
      member = row.fetch(:member)
      RBS::Parser.parse_signature("class Example\n  #{member}\nend\n")
      subject, origins = Replay.bind(source, row)
      emit = lambda do |text, expected|
        lines << "example : acceptsMember #{subject} (#{origins.fetch(0)}) #{text.bytes} = #{expected} := by decide +kernel"
      end
      emit.call(member, true)
      emit.call(member + " | ...", false)
      emit.call(member.sub(/def .*?:/, "def wrong:"), false)
      emit.call(member.sub(/-> .*/, "-> untyped"), false)
      emit.call(member.sub(/\([^)]*\)/, "(String)"), false)
      if member.include?("[T]")
        emit.call(member.sub("(T)", "(top)"), false)
        emit.call(member.sub("-> T", "-> self"), false)
      end
    end
    reader = "def read; @field end"
    row = SourceExits.rows(reader, members: true).fetch(0)
    refute row.key?(:member)
    subject, origins = Replay.bind(reader, row)
    lines << "example : acceptsMember #{subject} (#{origins.first}) #{'def read: () -> true'.bytes} = false := by decide +kernel"
    Dir.mktmpdir do |dir|
      env = { "LEAN_PATH" => dir }
      %w[SourceExits MemberBytes Lookup Frontier BoolFrontier].each do |model|
        system(env, "lean", "-o", File.join(dir, "#{model}.olean"), "#{model}.lean", chdir: __dir__, exception: true)
      end
      File.write(File.join(dir, "Members.lean"), lines.join("\n"))
      output, status = Open3.capture2e(env, "lean", "Members.lean", chdir: dir)
      assert status.success?, output
      assert_includes output, "does not depend on any axioms"
    end
  end
end
