# frozen_string_literal: true

# Check the dispatch and reusable workflow boundary without starting a run.
require "minitest/autorun"
require "json"
require "open3"
require "tmpdir"
require "yaml"

class ResultSwitchesTest < Minitest::Test
  SWITCHES = %w[full_parameters forward_results self_results isolated_results rescue_exits rescue_callers].freeze

  def setup
    dir = File.expand_path("../../.github/workflows", __dir__)
    @caller = YAML.safe_load_file("#{dir}/targets.yml")
    @target = YAML.safe_load_file("#{dir}/target.yml")
  end

  def inputs(workflow, trigger)
    (workflow["on"] || workflow.fetch(true)).fetch(trigger).fetch("inputs")
  end

  def test_both_paths_forward_independent_boolean_inputs
    steps = @target.fetch("jobs").fetch("measure").fetch("steps")
    step = steps.fetch(steps.index { _1["run"]&.include?("timed own_results ") })
    env = step.fetch("env")
    SWITCHES.each do |name|
      [inputs(@caller, "workflow_dispatch"), inputs(@target, "workflow_call")].each do |options|
        assert_equal "boolean", options.fetch(name).fetch("type")
        assert_equal false, options.fetch(name).fetch("default")
      end
      %w[measure fresh].each do |job|
        path = @caller.fetch("jobs").fetch(job)
        assert_equal "./.github/workflows/target.yml", path.fetch("uses")
        assert_equal "${{ inputs.#{name} || false }}", path.fetch("with").fetch(name)
      end
      flag = name == "rescue_exits" ? "" : " && '1' || '0'"
      assert_equal "${{ inputs.#{name}#{flag} }}", env.fetch("SIGFACTORY_#{name.upcase}")
    end
  end

  def test_callers_require_rescue_exits_before_measurement
    step = @target.fetch("jobs").fetch("measure").fetch("steps").find { _1["run"]&.include?("timed own_results ") }
    script = step.fetch("run")
    guard = script.index("if [[ $SIGFACTORY_RESCUE_CALLERS == 1")
    measurement = script.index("timed own_results ")
    assert_operator guard, :<, measurement
    assert_includes script[guard...measurement], "$SIGFACTORY_RESCUE_EXITS != true"
    assert_includes script[guard...measurement], "exit 1"
  end

  def test_only_matrix_modes_can_start_a_measurement
    steps = @target.fetch("jobs").fetch("measure").fetch("steps")
    script = steps.find { _1["name"] == "Run the target" }.fetch("run")
    guard = script.split("started=$(date").first
    modes = JSON.parse(inputs(@target, "workflow_call").fetch("modes").fetch("default"))
    assert_equal ["shipped-off"], modes
    (modes + %w[shipped-on bare-off bare-on templates templates-on]).each do |mode|
      assert system({ "MODE" => mode }, "bash", "-eu", "-c", guard)
    end
    [nil, "", "other"].each do |mode|
      _, status = Open3.capture2e({ "MODE" => mode }, "bash", "-eu", "-c", guard)
      assert_equal 2, status.exitstatus
    end
  end

  def test_parameter_comparison_only_runs_in_kept_measurements
    [inputs(@caller, "workflow_dispatch"), inputs(@target, "workflow_call")].each do |options|
      input = options.fetch("compare_parameters")
      assert_equal "boolean", input.fetch("type")
      assert_equal false, input.fetch("default")
    end
    jobs = @caller.fetch("jobs")
    refute jobs.fetch("fresh").fetch("with").key?("compare_parameters")
    assert_equal "${{ inputs.compare_parameters || false }}", jobs.fetch("measure").fetch("with").fetch("compare_parameters")
    step = @target.fetch("jobs").fetch("measure").fetch("steps").find { _1["run"]&.include?("timed own_results ") }
    assert_equal "${{ inputs.compare_parameters }}", step.fetch("env").fetch("COMPARE_PARAMETERS")
    script = step.fetch("run")
    run = script[/unset SIGFACTORY_COMPARE_PARAMETERS SIGFACTORY_PARAMETER_CONTROL.*?unset SIGFACTORY_COMPARE_PARAMETERS SIGFACTORY_PARAMETER_CONTROL/m]
    carry = script[/for folder in own renamable; do.*\z/m]
    refute_nil run
    refute_nil carry
    cases = [true, false].product([true, false], [0, 1])
    # A comparison needs both reports even if the own run succeeded.
    cases += %w[control on].map { |missing| [true, false, 0, missing] }
    cases.each do |enabled, full, status, missing|
      Dir.mktmpdir do |root|
        env = { "MODE" => "shipped-off", "COMPARE_PARAMETERS" => enabled.to_s, "RUNNER_TEMP" => root, "SIGFACTORY_COMPARE_PARAMETERS" => "1",
                "SIGFACTORY_PARAMETER_CONTROL" => "1", "SIGFACTORY_FULL_PARAMETERS" => full ? "1" : "0" }
        shell = <<~BASH
          set -eu
          app=shop
          carry="$RUNNER_TEMP/gem-part"
          gemstatus=0
          mkdir -p "$carry" "$RUNNER_TEMP/own/parameters-on/app" "$RUNNER_TEMP/own/app"
          timed() {
            echo "${SIGFACTORY_COMPARE_PARAMETERS:-off} ${SIGFACTORY_PARAMETER_CONTROL:-off}" > "$RUNNER_TEMP/flag"
            if [[ ${SIGFACTORY_COMPARE_PARAMETERS:-off} == 1 ]]; then
              echo '{"status":"complete"}' > "$RUNNER_TEMP/own/parameter-comparison.json"
            fi
            return #{status}
          }
          #{run}
          test -z "${SIGFACTORY_PARAMETER_CONTROL:-}"
          mkdir -p "$RUNNER_TEMP/renamable"
          if [[ $SIGFACTORY_FULL_PARAMETERS == 1 ]]; then
            echo full > "$RUNNER_TEMP/renamable/full_check.json"
            echo tests > "$RUNNER_TEMP/renamable/full_check_tests.json"
          fi
          if [[ $COMPARE_PARAMETERS == true && $gemstatus == 0 ]]; then
            for side in control on; do
              if [[ $side != "#{missing}" ]]; then
                mkdir -p "$carry/$side"
                echo '{}' > "$carry/$side/parameter-changes.json"
              fi
            done
          fi
          #{carry}
        BASH
        assert_equal !enabled || (status.zero? && missing.nil?), system(env, "bash", "-c", shell)
        assert_equal enabled ? "1 1" : "off off", File.read("#{root}/flag").strip
        reports = Dir.glob("#{root}/gem-part/renamable/full_check*.json").sort
        assert_equal full ? %w[full tests] : [], reports.map { File.read(_1).strip }
        own = "#{root}/gem-part/own"
        assert_equal !enabled && status.zero?, File.directory?("#{own}/app")
        assert_equal !enabled && status.zero?, File.directory?("#{own}/parameters-on")
        unless enabled
          refute File.exist?("#{own}/parameter-comparison.json")
          next
        end

        assert_equal status.zero? ? "complete" : "missing", JSON.parse(File.read("#{own}/parameter-comparison.json")).fetch("status")
      end
    end
  end

  def test_permissions_are_unchanged
    read = { "contents" => "read" }
    write = { "contents" => "write" }
    assert_equal read, @caller.fetch("permissions")
    assert_equal read, @target.fetch("permissions")
    assert_equal({ "measure" => write, "fresh" => write },
                 @caller.fetch("jobs").transform_values { _1["permissions"] }.compact)
    assert_equal({ "measure" => read, "numbers" => read, "publish" => write },
                 @target.fetch("jobs").transform_values { _1["permissions"] }.compact)
  end
end
