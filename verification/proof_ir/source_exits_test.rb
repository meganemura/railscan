# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tmpdir"
require_relative "replay"
require_relative "source_exits"

class SourceExitsTest < Minitest::Test
  def method_text(expr)
    "def choose(value)\n  #{expr}\nend"
  end

  def proposal(text)
    rows = SourceExits.rows(text)
    assert_equal 1, rows.size
    rows.first
  end

  def test_binding
    source = method_text("value")
    row = proposal(source)
    %i[start stop key digest name argument exits].each do |key|
      assert_raises(RuntimeError) { Replay.bind(source, row.merge(key => nil)) }
    end
    assert_raises(RuntimeError) { Replay.bind(method_text("false"), row) }
    assert_raises(RuntimeError) { Replay.bind(source, row.merge(exits: [{ line: 3, value: "arg:0" }])) }
  end

  def test_span_and_compiler_boundaries
    source = method_text("value")
    row = proposal(source)
    assert_raises(RuntimeError) { Locations.confirm(Locations.index("# decoy\n" + source), row) }
    decoy = "text = <<~DOC\n#{source}\nDOC\n"
    assert_empty Locations.index(decoy)
    assert_raises(RuntimeError) { Locations.normalize([[:send, :hidden]], false) }
    assert_raises(RuntimeError) { Locations.normalize([[:getlocal_WC_0, 3]], false) }
    assert_raises(RuntimeError) { Locations.normalize([:label_0, [:branchif, :label_0]], false) }
    assert_raises(KeyError) { Locations.normalize([[:branchif, :label_9]], false) }
  end

  def test_binary_archive_is_ruby_source
    source = method_text("nil")
    ["REGEX = /\\p{letter}/\n", "# coding: ISO-8859-1\nTEXT = \"\xff\"\n",
     "#!/usr/bin/ruby\n# coding: ISO-8859-1\nTEXT = \"\xff\"\n"].each do |header|
      bytes = (header + source).b.freeze
      row = proposal(bytes)
      assert_equal header.bytesize, row[:start]
      assert_equal [".push .noneValue", ".leave"], Locations.confirm(Locations.index(bytes), row)
      assert_equal Encoding::BINARY, bytes.encoding
    end
    bad = "TEXT = \"\xff\"\n".b + source
    error = assert_raises(SourceEncoding::Refused) { Locations.index(bad) }
    assert_match(/invalid bytes/, error.message)
    assert_raises(SourceEncoding::Refused) { SourceExits.rows(bad) }
    assert_raises(SourceEncoding::Refused) { SourceExits.rows("# coding: unknown-xyz\n".b + source) }
    # A reader discrepancy must stop the input even if the body is ASCII.
    reader = Ripper.new(source)
    reader.define_singleton_method(:encoding) { Encoding::ISO_8859_1 }
    mismatch = assert_raises(SourceEncoding::Refused) { SourceEncoding.validate(source, Prism.parse(source), reader) }
    assert_match(/encoding disagreement/, mismatch.message)
  end

  def test_check_without_trusting_proposer
    lines = ["import SourceExits", "open Sigfactory.SourceExits", "#print axioms sound", "#print axioms exactOrigin", "#print axioms agreement", "#print axioms labelAgreement", "#print axioms sameBinding"]
    verify = lambda do |(subject, claim), expected|
      lines << "example : check #{subject} [#{claim.join(', ')}] = #{expected} := by decide +kernel"
    end
    ["value", "self", "@field", "value ? self : nil", "value || @x", "@x && false"].each do |expr|
      source = method_text(expr)
      row = proposal(source)
      subject, = Replay.bind(source, row)
      ops = Locations.confirm(Locations.index(source), row) do |label, words|
        lines << "example : matchesWords #{subject} #{label} [#{words.join(', ')}] = true := by decide +kernel"
        unless label.empty?
          index = words.index { _1.start_with?(".mark ") }
          missing = words.dup
          missing.delete_at(index)
          moved = missing.dup.insert(index - 1, words.fetch(index))
          renamed = words.map { _1.start_with?(".mark ") ? ".mark [0]" : _1 }
          [missing, moved, renamed, words + [words.fetch(index)]].each do |bad|
            lines << "example : matchesWords #{subject} #{label} [#{bad.join(', ')}] = false := by decide +kernel"
          end
        end
      end
      lines << "example : matchesCode #{subject} [#{ops.join(', ')}] = true := by decide +kernel"
      verify.call(Replay.bind(source, row), true)
      wrong = row.merge(exits: [{ line: 2, value: "true" }])
      verify.call(Replay.bind(source, wrong), false)
    end
    ["def a; self end", "def a!;   false; end", "def a?() @x end"].each do |text|
      row = proposal(text)
      verify.call(Replay.bind(text, row), true)
      Locations.confirm(Locations.index(text), row)
    end
    original = proposal("def a; self end")
    ["def a; false; self end", "def a; self; nil; end", "def a; value; end",
     "def a(x); self; end", "def a; self # end", "def a; self; end; run"].each do |text|
      verify.call(Replay.arguments(text, original.merge(stop: text.bytesize)), false)
    end
    ["def cast(input) # reader\n  # no call\n  input\nend",
     "def cast input\n  input # result\nend"].each do |text|
      row = proposal(text)
      verify.call(Replay.bind(text, row), true)
      Locations.confirm(Locations.index(text), row) do |_, _, binder|
        lines << "example : bindingCheck #{row[:name].bytes} #{text.bytes} #{binder} = true := by decide +kernel"
        lines << "example : bindingCheck #{row[:name].bytes} #{text.bytes} [120] = false := by decide +kernel"
      end
    end
    projection = proposal("def cast(input)\n  input\nend")
    ["def cast(input)\n  other\nend", "def cast(input = false)\n  input\nend",
     "def cast(input)\n  return nil # ignored?\n  input\nend",
     "def cast(input)\n  input; false # ignored?\nend"].each do |text|
      verify.call(Replay.arguments(text, projection.merge(stop: text.bytesize)), false)
    end
    source = method_text("value ? self : nil")
    row = proposal(source)
    verify.call(Replay.bind(source, row.merge(exits: row[:exits].take(1))), false)
    verify.call(Replay.bind(source, row.merge(exits: row[:exits].reverse)), false)
    original = method_text("value || @x")
    other = method_text("value && @x")
    row = proposal(original)
    assert_equal row[:exits], proposal(other)[:exits]
    subject, = Replay.bind(original, row)
    ops = Locations.confirm(Locations.index(other), row)
    lines << "example : matchesCode #{subject} [#{ops.join(', ')}] = false := by decide +kernel"
    ops = Locations.confirm(Locations.index(original), row)
    lines << "example : matchesCode #{subject} [#{ops.join(', ').sub('true 2', 'true 1')}] = false := by decide +kernel"
    # Supply forged evidence directly to the Lean boundary, bypassing Prism.
    row = proposal(method_text("value"))
    ["value", "return false; value", "value\n  rescue\n  value", "yield", "!value"].each do |expr|
      source = method_text(expr)
      source = source.sub("(value)", "") if expr == "value"
      verify.call(Replay.arguments(source, row.merge(stop: source.bytesize, argument: expr != "value")), false)
    end
    Dir.mktmpdir do |dir|
      path = File.join(dir, "Checks.lean")
      File.write(path, lines.join("\n"))
      system("lean", "-o", File.join(dir, "SourceExits.olean"), "SourceExits.lean", chdir: __dir__, exception: true)
      output, status = Open3.capture2e({ "LEAN_PATH" => dir }, "lean", path, chdir: dir)
      assert status.success?, output
      assert_equal 5, output.scan("does not depend on any axioms").size
    end
  end
end
