# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "json"
require "open3"
require_relative "writer_result"

class ProjectionCheckerTest < Minitest::Test
  SOURCE = <<~RUBY
    class Recorder
      def store(obj, value)
        obj[0] = value
      end
      def label(obj)
        store(obj, "s").size
      end
      def number(obj)
        store(obj, 7).succ
      end
      def external(obj, input)
        store(obj, input).size
      end
    end
  RUBY

  # A closed fixture, never a rule for unknown dispatch or frame effects.
  def signature(source, stable:)
    node = Prism.parse(source).value.breadth_first_search { _1.is_a?(Prism::DefNode) }
    frame = Inference::StringExits.new(source, "fixture.rb").frame(node)
    projection = Inference::WriterResult.projection(node, frame)
    return "(untyped, untyped) -> untyped" unless stable && projection == [:argument, 1]
    "[A] (untyped, A) -> A"
  end

  def check(dir, source, stable:)
    File.write("#{dir}/app/recorder.rb", source)
    File.write("#{dir}/sig/recorder.rbs", <<~RBS)
      class Recorder
        def store: #{signature(source, stable:)}
        def label: (untyped) -> untyped
        def number: (untyped) -> untyped
        def external: (untyped, untyped) -> untyped
      end
    RBS
    output, status = Open3.capture2e("scarp", "check", "--format=json", "--calls", "--output=calls.json", chdir: dir)
    assert status.success?, output
    file = JSON.parse(File.read("#{dir}/calls.json")).fetch("files").find { _1["path"] == "app/recorder.rb" }
    assert_empty file["diagnostics"]
    expected = signature(source, stable:).start_with?("[A]") ? 5 : 3
    assert_equal [expected, 7 - expected, 0], file.fetch("stats").values_at("typed_calls", "untyped_calls", "error_calls")
    file.fetch("calls").to_h do |call|
      [[call.fetch("start").fetch("line"), call.fetch("method_name")], call["method_decls"]]
    end
  end

  def test_per_call_instantiation_and_retraction
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/sig")
      Dir.mkdir("#{dir}/app")
      File.write("#{dir}/Steepfile", "target :fixture do\n  signature 'sig'\n  check 'app'\nend\n")
      before = check(dir, SOURCE, stable: false)
      after = check(dir, SOURCE, stable: true)
      assert_equal before.keys.sort, after.keys.sort
      assert_equal [[6, "size"], [9, "succ"]], after.keys.select { before[_1] != after[_1] }.sort, after.inspect
      assert_equal ["::String#size"], after.fetch([6, "size"])
      assert_equal ["::Integer#succ"], after.fetch([9, "succ"])
      assert_empty Array(after.fetch([12, "size"]))
      changed = SOURCE.sub("obj[0] = value", "obj.[]=(0, value)")
      assert_equal before, check(dir, changed, stable: true)
    end
  end
end
