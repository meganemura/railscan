# frozen_string_literal: true

# keep.sh against a bare repository on disk: jobs that push at the same
# time each keep their target, and none loses another's.
require "minitest/autorun"
require "tmpdir"
require "json"
require "open3"
require "yaml"
require_relative "numbers"
require_relative "run_folder"

class KeepTest < Minitest::Test
  KEEP = File.expand_path("keep.sh", __dir__)
  RUN = "2026-12-15T0300Z-abcdef0"

  def git(*args, chdir:)
    out, status = Open3.capture2e("git", *args, chdir:)
    assert status.success?, out
    out
  end

  def clone(origin, place)
    git("clone", "-q", origin, place, chdir: Dir.tmpdir)
    git("config", "user.name", "keeper", chdir: place)
    git("config", "user.email", "keeper@example.com", chdir: place)
    place
  end

  def test_failed_own_does_not_carry_an_old_summary
    workflow = YAML.safe_load_file(File.expand_path("../../.github/workflows/target.yml", __dir__))
    steps = workflow.fetch("jobs").fetch("measure").fetch("steps")
    script = steps.find { _1["name"] == "Run the target" }.fetch("run")
    run = script[/if \[\[ -e \$RUNNER_TEMP\/own .*?(?=# own_results.rb works)/m]
    carry = script[/carry=\$RUNNER_TEMP\/gem-part.*\z/m]
    [0, 5].each do |code|
      Dir.mktmpdir do |dir|
        shell = <<~BASH
          set -eu
          app=shop
          MODE=shipped-off
          COMPARE_PARAMETERS=false
          gemstatus=0
          mkdir -p "$RUNNER_TEMP/own" "$RUNNER_TEMP/gem-part/own"
          echo stale > "$RUNNER_TEMP/own/summary.json"
          echo stale > "$RUNNER_TEMP/gem-part/own/summary.json"
          keep_tail() { :; }
          timed() {
            mkdir "$RUNNER_TEMP/own"
            echo partial > "$RUNNER_TEMP/own/single.json"
            return #{code}
          }
          #{run}
          extra=(--gem "$RUNNER_TEMP/own" "$gemstatus")
          #{carry}
        BASH
        out, status = Open3.capture2e({ "RUNNER_TEMP" => dir }, "bash", "-c", shell)
        assert status.success?, out
        refute File.exist?("#{dir}/gem-part/own")
        assert_equal [1, code].max.to_s, File.readlines("#{dir}/gem-part/arguments").last.strip
      end
    end
  end

  def test_failed_retry_keeps_the_previous_document
    Dir.mktmpdir do |dir|
      origin = "#{dir}/origin.git"
      git("init", "-q", "--bare", "-b", "main", origin, chdir: dir)
      seed = clone(origin, "#{dir}/seed")
      git("commit", "-q", "--allow-empty", "-m", "start", chdir: seed)
      git("push", "-q", "origin", "HEAD:main", "HEAD:targets", chdir: seed)
      env = { "KEPT_FOLDER" => "#{dir}/kept" }
      file = "#{dir}/shelf.json"
      output = RunFolder.write("#{dir}/run", last: [], untyped: 3)
      doc = Numbers.of(target: "shelf", output:, status: 0, sigfactory: "a" * 40)
      own = { "methods" => 2, "methods_typed" => 1, "ivars" => 0, "ivars_typed" => 0 }
      good = doc.merge("gem" => { "status" => 0, "check_lines" => 0, "untyped_calls" => 1, "own_results" => own })
      bad = doc.merge("gem" => { "status" => 5 })
      assert_includes Numbers.missing(bad), "own results missing (gem status 5)"
      [good, bad].each do |attempt|
        File.write(file, JSON.generate(attempt))
        out, status = Open3.capture2e(env, "bash", KEEP, RUN, "", file, chdir: seed)
        assert status.success?, out
        assert_includes out, "Missing own results" if attempt == bad
        assert_equal good, JSON.parse(File.read("#{dir}/kept/runs/#{RUN}/shelf.json"))
      end
    end
  end

  def test_jobs_that_push_together_keep_every_target
    Dir.mktmpdir do |dir|
      origin = "#{dir}/origin.git"
      git("init", "-q", "--bare", "-b", "main", origin, chdir: dir)
      seed = clone(origin, "#{dir}/seed")
      git("commit", "-q", "--allow-empty", "-m", "start", chdir: seed)
      git("push", "-q", "origin", "HEAD:main", "HEAD:targets", chdir: seed)
      output = RunFolder.write("#{dir}/run", last: [], untyped: 3)
      targets = %w[crates parcels sacks]
      jobs = targets.map do |target|
        file = "#{dir}/#{target}.json"
        document = Numbers.of(target:, output:, status: 0, sigfactory: "a" * 40, started: "2026-12-15T03:00:00Z")
        File.write(file, JSON.generate(document))
        place = clone(origin, "#{dir}/job-#{target}")
        env = { "KEPT_FOLDER" => "#{dir}/kept-#{target}", "GITHUB_RUN_ID" => "42" }
        Thread.new { Open3.capture2e(env, "bash", KEEP, RUN, "", file, chdir: place) }
      end
      jobs.map(&:value).each { |out, status| assert status.success?, out }
      check = clone(origin, "#{dir}/check")
      git("checkout", "-q", "targets", chdir: check)
      assert_equal targets, JSON.parse(File.read("#{check}/index.json")).first["targets"].keys.sort
      log = git("log", "--format=%s", "targets", chdir: check).lines.map(&:chomp)
      assert_equal targets.map { "Keep #{_1} of #{RUN} (Actions run 42)" }.sort, log.grep(/\AKeep /).sort
    end
  end
end
