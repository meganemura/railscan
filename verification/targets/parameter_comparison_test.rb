# frozen_string_literal: true

# Only calls at the same unique site are paired. The slot denominator
# comes from source, even if a signature or a decision is missing.
require "minitest/autorun"
require "tmpdir"
require "hegel"
require_relative "own_results"
require_relative "parameter_control"

class ParameterComparisonTest < Minitest::Test
  include Hegel::Syntax::Methods
  Compare = OwnResults::ParameterComparison
  PATH = "app/shelf.rb"

  def document(kinds)
    calls = kinds.map do |kind|
      { "start" => { "line" => 2, "column" => 7 }, "end" => { "line" => 2, "column" => 13 },
        "method_name" => "size", "kind" => kind }
    end
    { "files" => [{ "path" => PATH, "calls" => calls }] }
  end

  def test_receiver_report_uses_both_final_documents_from_this_run
    Dir.mktmpdir do |dir|
      other = "#{dir}/parameters-on"
      run_copy(dir, "untyped")
      run_copy(other, "::String")
      source = OwnResults::Source.new("#{dir}/app")
      output = "#{dir}/parameter-receivers.json"
      File.write("#{other}/app/.sigfactory/results.json", JSON.generate(parameters: []))
      docs = [document(["untyped"]), document(["typed"])]
      [docs.reverse, [docs.first, nil], [docs.first, docs.last.merge("checker" => "steep")]].each do |pair|
        assert_raises(RuntimeError) { Compare.save(dir, other, source, Set[PATH], pair) }
        refute File.exist?(output)
      end

      Compare.save(dir, other, source, Set[PATH], docs)
      assert_equal "complete", Compare.read("#{dir}/parameter-comparison.json").fetch("status")
      assert_equal({ "other" => 1 }, Compare.read(output).fetch("counts"))
    end
  end

  def test_pairing_needs_one_site_on_each_side
    Hegel.test(test_cases: 35, seed: 11) do |tc|
      n = tc.draw(integers(min_value: 0, max_value: 6))
      changes = Compare.changes(document(["untyped"]), document(["typed"] * n))
      assert_equal n == 1, changes.fetch(0)[:paired]
      assert_equal n, changes.first[:on].size
    end
    assert_empty Compare.changes(document(["typed"]), document(["typed"]))
  end

  def run_copy(dir, type)
    FileUtils.mkdir_p("#{dir}/app/app")
    FileUtils.mkdir_p("#{dir}/app/sig/sigfactory")
    FileUtils.mkdir_p("#{dir}/app/.sigfactory")
    File.write("#{dir}/app/#{PATH}", <<~RUBY)
      class Shelf
        def pack(box, tag:) = box.size
        def lost(item) = item
      end
    RUBY
    File.write("#{dir}/app/sig/sigfactory/shelf.rbs", <<~RBS)
      class ::Shelf
        def pack: (#{type} box, tag: untyped) -> untyped
      end
    RBS
    File.write("#{dir}/calls-after.json", JSON.generate(document([type == "untyped" ? "untyped" : "typed"])))
  end

  def test_stage_reads_back_generated_and_own_slots
    Dir.mktmpdir do |dir|
      run_copy(dir, "::String")
      root = "#{dir}/app"
      generated = "#{root}/sig/sigfactory/shelf.rbs"
      FileUtils.mkdir_p("#{root}/sig/own_results")
      own = "#{root}/sig/own_results/results.rbs"
      File.write(own, "class ::Shelf\n  private def lost: (::Integer item) -> nil\nend\n")
      source = OwnResults::Source.new(root)
      expected = Compare.slots(root, source, Set[PATH])
      gains = expected.keys.map { |key, slot| { method: key, slot: slot } }
      commands = []
      runner = Object.new
      runner.define_singleton_method(:sh) do |copy, *args|
        commands << args.last
        File.write(generated, "class ::Shelf\nend\n") if args.last == "rbs"
        ["", true]
      end
      observed = document(["typed"])
      runner.define_singleton_method(:scarp) { |*| observed }
      stage = -> { OwnResults::ParameterControl.stage(root, gains, source, Set[PATH], expected, document(["typed"]), runner) }
      assert stage.call
      assert_equal %w[facts rbs], commands
      assert_equal 1, File.read(own).scan("def pack:").size
      assert_includes File.read(own), "private def lost: (::Integer item) -> nil"
      observed = document(["untyped"])
      refute stage.call
      observed = document(["typed"])
      File.write(own, File.read(own).sub("::String", "untyped"))
      refute stage.call
    end
  end

  def test_control_keeps_off_results_and_variables
    Dir.mktmpdir do |dir|
      other = "#{dir}/parameters-on"
      run_copy(dir, "untyped")
      run_copy(other, "::String")
      File.write("#{other}/app/.sigfactory/results.json", JSON.generate(parameters: []))
      source = OwnResults::Source.new("#{dir}/app")
      file = "sig/sigfactory/shelf.rbs"
      path = "#{dir}/app/#{file}"
      control = OwnResults::ParameterControl
      [dir, other].each { |d| File.write("#{d}/app/.sigfactory/facts.json", JSON.generate(types_from_bodies: d == other)) }
      Hegel.test(test_cases: 8, seed: 19) do |tc|
        n = tc.draw(integers(min_value: 1, max_value: 100))
        original = "class Shelf\n  @weight: Integer\n  def pack: (untyped box, tag: untyped) -> #{n}\nend\n"
        File.write(path, original)
        rows = Compare.compare(dir, other, source, Set[PATH])[:slots]
        fault = nil
        docs = [document(["untyped"]), document(["typed"])]
        runner = Object.new
        runner.define_singleton_method(:scarp) do |root, out, calls:|
          changed = out.end_with?("after.json")
          expected = changed ? original.sub("untyped box", "::String box") : original
          raise "unexpected signature" unless calls && File.read("#{root}/#{file}") == expected

          doc = docs[changed ? 1 : 0]
          doc["files"].first["diagnostics"] = ["error"] if changed == fault
          doc
        end
        run = -> { control.run(dir, source, Set[PATH], rows, documents: docs, runner: runner) }
        assert_equal "complete", run.call[:status]
        fault = true
        assert_equal "diagnostics_changed", run.call[:status]
        fault = false
        assert_equal "missing", run.call[:status]
        assert_equal original, File.read(path)
      end
    end
  end

  def test_the_same_three_slots_survive_a_missing_declaration_and_a_refusal
    Dir.mktmpdir do |dir|
      other = "#{dir}/parameters-on"
      run_copy(dir, "untyped")
      run_copy(other, "::String")
      row = { owner: "::Shelf", method: "pack" }
      decisions = [row.merge(parameter: "box", type: "::String"),
                   row.merge(parameter: "tag", reason: "no call"),
                   row.merge(method: "other", parameter: "tag", reason: "no call")]
      File.write("#{other}/app/.sigfactory/results.json", JSON.generate(parameters: decisions))
      source = OwnResults::Source.new("#{dir}/app")
      result = Compare.compare(dir, other, source, Set[PATH])
      assert_equal 3, result[:total]
      assert_equal({ typed: 0, untyped: 2, missing: 1 }, result[:off])
      assert_equal({ typed: 1, untyped: 1, missing: 1 }, result[:on])
      assert_equal ["tag"], result[:decisions][:refused].map { _1["parameter"] }
      assert_equal ["box"], result[:decisions][:accepted].map { _1["parameter"] }
      assert_equal [1, 0], result[:untyped_calls]
      File.write("#{other}/app/#{PATH}", "class Shelf; end")
      assert_raises(RuntimeError) { Compare.compare(dir, other, source, Set[PATH]) }
    end
  end

  def test_control_rejects_other_documents_and_stale_gains
    Dir.mktmpdir do |dir|
      other = "#{dir}/parameters-on"
      run_copy(dir, "untyped")
      run_copy(other, "::String")
      [dir, other].each { |d| File.write("#{d}/app/.sigfactory/facts.json", JSON.generate(types_from_bodies: d == other)) }
      File.write("#{other}/app/.sigfactory/results.json", JSON.generate(parameters: []))
      source = OwnResults::Source.new("#{dir}/app")
      docs = [document(["untyped"]), document(["typed"])]
      rows = Compare.compare(dir, other, source, Set[PATH], documents: docs)[:slots]
      calls = 0
      runner = Object.new
      runner.define_singleton_method(:scarp) { |*, **| calls += 1; docs.fetch(calls - 1) }
      run = -> { OwnResults::ParameterControl.run(dir, source, Set[PATH], rows, documents: docs, runner: runner) }
      docs.last["files"].first["calls"].first["method_name"] = "length"
      assert_raises(RuntimeError) { Compare.compare(dir, other, source, Set[PATH], documents: docs) }
      assert_equal "missing", run.call[:status]
      docs.last["files"].first["calls"].first["method_name"] = "size"
      run_copy(other, "::Integer")
      assert_equal "missing", run.call[:status]
      assert_equal 0, calls
    end
  end

  def test_failed_save_cannot_leave_a_previous_control
    Dir.mktmpdir do |dir|
      other = "#{dir}/parameters-on"
      run_copy(dir, "untyped")
      run_copy(other, "::String")
      File.write("#{other}/app/.sigfactory/results.json", JSON.generate(parameters: []))
      source = OwnResults::Source.new("#{dir}/app")
      docs = [document(["untyped"]), document(["typed"])]
      Compare.save(dir, other, source, Set[PATH], docs)
      docs.last["files"].first["calls"].first["method_name"] = "length"
      assert_raises(RuntimeError) { Compare.save(dir, other, source, Set[PATH], docs) }
      assert_equal "missing", Compare.read("#{dir}/parameter-comparison.json").fetch("status")
      refute File.exist?("#{dir}/parameter-receivers.json")
    end
  end
end

class ParameterEffectsTest < Minitest::Test
  def test_switches_and_other_producers_are_observed_separately
    Dir.mktmpdir do |base|
      other = "#{base}/on"
      compare = -> { OwnResults::ParameterComparison.effects(base, other) }
      assert_equal "missing", compare.call[:status]
      [base, other].each do |root|
        FileUtils.mkdir_p("#{root}/app/.sigfactory")
        File.write("#{root}/app/.sigfactory/facts.json", JSON.generate(types_from_bodies: false))
        File.write("#{root}/typed.json", JSON.generate(methods: {}, ivars: {}))
      end
      assert_equal "off", compare.call[:status]
      File.write("#{other}/app/.sigfactory/facts.json", JSON.generate(types_from_bodies: true))
      assert_equal "missing", compare.call[:status]
      path = "#{other}/app/.sigfactory/results.json"
      File.write(path, JSON.generate(methods: [], variables: []))
      assert_equal "unchanged", compare.call[:status]
      File.write("#{base}/typed.json", JSON.generate(methods: { "::Box#size" => "Integer" }, ivars: {}))
      File.write(path, JSON.generate(methods: [{ type: "Integer" }], variables: [{ type: "String" }]))
      result = compare.call
      assert_equal "concurrent", result[:status]
      assert_equal 1, result[:producers]["methods"][:probe_changes]
      assert_equal 1, result[:producers]["ivars"][:gem_acceptances]
      assert_nil result[:parameter_only_gain]
    end
  end
end
