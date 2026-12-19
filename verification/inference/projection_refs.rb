# frozen_string_literal: true

# Closed synthetic controls only. No project files or signatures are
# changed. Inspect refs for both potential owners under the same source.
require "tmpdir"
require_relative "../../lib/sigfactory/scarp_project"
require "bundler"
require_relative "argument_coverage"
require "json"
require "open3"
require_relative "writer_result"

module Inference
  module ProjectionRefs
    module_function

    EXAMPLES = ["Left.new", "flag ? Left.new : Right.new", "flag ? Left.new : external", "external",
                "flag ? external : Right.new"].freeze

    def run(tydy, expression, mode:, concrete: false)
      expression = EXAMPLES.find { _1 == expression } or raise "not a fixture"
      receiver = case mode
                 when :direct then "(#{expression})"
                 when :alias then "(local = (#{expression}))"
                 else "store(obj, #{expression})"
                 end
      source = <<~SRC
        class Left
          def stamp = 1
        end
        class Right
          def stamp = "two"
        end
        class Recorder
          def store(obj, value)
            obj[0] = value
          end
          def run(obj, flag, external)
            #{receiver}.stamp
          end
        end
      SRC
      node = Prism.parse(source).value.breadth_first_search { _1.is_a?(Prism::DefNode) && _1.name == :store }
      projection = WriterResult.projection(node, StringExits.new(source, "fixture.rb").frame(node))
      # Only these two unmodified constructors exist in this closed fixture.
      tree = Prism.parse(source).value
      call = tree.breadth_first_search { _1.is_a?(Prism::CallNode) && _1.name == :store }
      coverage = ArgumentCoverage.new
      coverage.add(:run, call.arguments.arguments.last) do |leaf|
        { "Left.new" => "::Left", "Right.new" => "::Right" }[leaf.slice]
      end if call
      stable = mode == :unsafe_control || (mode == :guarded && coverage.export?(required: [:run], closed: true))
      signature = stable && projection == [:argument, 1] ? "[A] (untyped, A) -> A" : "(untyped, untyped) -> untyped"
      Dir.mktmpdir do |root|
        Dir.mkdir("#{root}/sig")
        Dir.mkdir("#{root}/app")
        File.write("#{root}/Steepfile", "target :fixture do\n  signature 'sig'\n  check 'app'\nend\n")
        File.write("#{root}/app/sample.rb", source)
        File.write("#{root}/sig/sample.rbs", <<~RBS)
          class Left
            def stamp: () -> #{concrete ? "::Integer" : "untyped"}
          end
          class Right
            def stamp: () -> #{concrete ? "::String" : "untyped"}
          end
          class Recorder
            def store: #{signature}
            def run: (untyped, untyped, untyped) -> untyped
          end
        RBS
        log, status = Open3.capture2e("scarp", "check", "--format=json", "--calls", "--results", "--output=calls.json", chdir: root)
        raise log unless status.success?
        file = JSON.parse(File.read("#{root}/calls.json")).fetch("files").find { _1["path"] == "app/sample.rb" }
        calls = file.fetch("calls").select { _1["method_name"] == "stamp" }
        raise "missing call" unless calls.one?
        File.write("#{root}/targets", "::Left#stamp\n::Right#stamp\n")
        output, err, status = Bundler.with_unbundled_env do
          Open3.capture3({ "BUNDLE_GEMFILE" => "#{tydy}/Gemfile" },
            "bundle", "exec", "ruby", "-I#{tydy}/lib", "#{tydy}/exe/tydy", "refs",
            "--each", "#{root}/targets", "--root", root, "--calls", "#{root}/calls.json")
        end
        refs = output.lines.map { JSON.parse(_1) }
        raise [status, err, output].inspect unless [0, 1].include?(status.exitstatus) &&
          refs.map { _1["method"] } == %w[::Left#stamp ::Right#stamp] &&
          refs.all? { [0, 1].include?(_1["exit"]) && !_1["error"] }
        # Evaluate only the fixed controls in a private namespace.
        scope = Module.new
        scope.module_eval(source)
        outcomes = [true, false].product([scope::Left, scope::Right]).map do |flag, type|
          scope::Recorder.new.run({}, flag, type.new)
        end.uniq.sort_by(&:to_s)
        if [:baseline, :guarded].include?(mode)
          raise "new diagnostic" unless file.fetch("diagnostics").empty?
          refs.each_with_index do |record, i|
            result = record.fetch("lines").last.fetch("result")
            complete = mode == :guarded && outcomes.one?
            raise "unsafe plan" unless result.fetch("complete") == complete &&
              record.fetch("exit") == (complete ? 0 : 1)
            next unless complete
            calls_in_plan = record.fetch("lines").filter_map { _1["reference"] }
                                  .select { _1["kind"] == "call" }.map { _1["line"] }
            raise "wrong reference" unless calls_in_plan == (outcomes == [[1, "two"].fetch(i)] ? [12] : [])
            raise "unexpected assumptions" unless result.fetch("assumptions").zero?
          end
        end
        entry = file.fetch("results").find { _1["method_name"] == "run" }
        exact = Sigfactory::ScarpProject.exact(entry, entry.fetch("body_type"))
        { expression:, mode:, stable:, outcomes:, entry:, exact:, call: calls.first, stats: file.fetch("stats"), diagnostics: file.fetch("diagnostics"),
          receiver: calls.first["receiver_type"], decls: calls.first["method_decls"], refs: }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  tydy = File.expand_path(ARGV.fetch(0))
  concrete = ARGV.include?("--concrete")
  Inference::ProjectionRefs::EXAMPLES.each do |expr|
    [:baseline, :unsafe_control, :guarded, :direct, :alias].each do |mode|
      puts JSON.generate(Inference::ProjectionRefs.run(tydy, expr, mode:, concrete:))
    end
  end
end
