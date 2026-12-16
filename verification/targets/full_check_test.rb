# frozen_string_literal: true

# An invented shop checks the command boundary and the artifact. The
# tests control the exit code without running an application.
require "minitest/autorun"
require "tmpdir"
require_relative "full_check"

class FullCheckTest < Minitest::Test
  def shop(status, templates: true, tests: false)
    Dir.mktmpdir do |dir|
      Dir.mkdir("#{dir}/config")
      Dir.mkdir("#{dir}/.sigfactory")
      File.write("#{dir}/config/sigfactory.rb", "Sigfactory.check_templates = #{templates}\n")
      File.write("#{dir}/bundle", <<~'SH')
        #!/bin/sh
        set -eu
        test "$SIGFACTORY_CHECKER" = scarp
        case "$3" in
          facts)
            grep -q "^Sigfactory.types_from_bodies = true" config/sigfactory.rb
            grep -q "^Sigfactory.check_templates = true" config/sigfactory.rb
            if grep -q "^Sigfactory.check_tests = true" config/sigfactory.rb; then tests=true; else tests=false; fi
            if grep -q "^Sigfactory.check_scripts = true" config/sigfactory.rb; then scripts=true; else scripts=false; fi
            echo "{\"check_templates\":$TEMPLATES,\"types_from_bodies\":true,\"check_tests\":$tests,\"check_scripts\":$scripts}" > .sigfactory/facts.json ;;
          rbs) touch generated ;;
          check)
            test -f generated
            test "$*" = "exec sigfactory check --json --no-baseline --frozen"
            if test "$STATUS" = 1; then
              echo '{"path":"app/shop.rb","line":2,"column":3,"id":"Ruby::NoMethod","message":"missing price","finding_id":"a"}'
              echo '{"path":"app/shop.rb","line":4,"column":5,"id":"Ruby::NoMethod","message":"missing price","folded_into":"a"}'
              echo '{"path":"test/shop_test.rb","line":6,"column":5,"id":"Ruby::NoMethod","message":"missing price","folded_into":"a"}'
              echo '{"path":"spec/shop_spec.rb","line":8,"column":5,"id":"Ruby::NoMethod","message":"missing price","folded_into":"a"}'
              echo '{"path":"test/cart_test.rb","line":3,"column":1,"id":"Ruby::NoMethod","message":"missing total","finding_id":"b"}'
              echo '{"path":"lib/shelf.rb","line":7,"column":1,"id":"Ruby::NoMethod","message":"missing shelf","finding_id":"c"}'
              echo '{"path":"lib/tasks/shop.rake","line":9,"column":1,"id":"Ruby::NoMethod","message":"missing price","folded_into":"a"}'
              echo '{"path":"config/routes.rb","line":5,"column":1,"id":"Ruby::NoMethod","message":"missing shelf","folded_into":"c"}'
            fi
            exit "$STATUS" ;;
          *) exit 2 ;;
        esac
      SH
      File.chmod(0o755, "#{dir}/bundle")
      path = "#{dir}/full_check.json"
      env = { "PATH" => "#{dir}:#{ENV.fetch("PATH")}", "TEMPLATES" => templates.to_s, "STATUS" => status.to_s }
      ok = system(env, RbConfig.ruby, File.join(__dir__, "full_check.rb"), dir, "shop", path, *("--tests" if tests), err: File::NULL)
      yield ok, File.exist?(path) && JSON.parse(File.read(path))
    end
  end

  def test_every_place_survives_grouping
    shop(1) do |ok, report|
      assert ok
      assert_equal [true, true, "scarp", "shop"], report.values_at("check_templates", "types_from_bodies", "checker", "target_commit")
      assert_equal [2, 4, 6, 8, 3, 7, 9, 5], report.fetch("diagnostics").map { _1.fetch("line") }
      assert_equal 3, report.dig("check", "lines")
      assert_kind_of Integer, report.fetch("seconds")
      refute report.key?("check_tests")
      refute report.key?("check_scripts")
    end
  end

  # With --tests both switches are on and only the places outside app/
  # and lib/'s Ruby count: the tests, a Rake task, and config/. The first
  # of them folded into a place in app/ or lib/ takes over its group, so
  # the group keeps one first read.
  def test_the_tests_keep_their_own_places
    shop(1, tests: true) do |ok, report|
      assert ok
      assert report.fetch("check_tests")
      assert report.fetch("check_scripts")
      assert_equal [6, 8, 3, 9, 5], report.fetch("diagnostics").map { _1.fetch("line") }
      assert_equal ["a", nil, "b", nil, "c"], report.fetch("diagnostics").map { _1["finding_id"] }
      assert_equal({ "places" => 5, "lines" => 3, "groups" => 3 }, report.fetch("check"))
    end
  end

  def test_only_a_clean_check_can_report_no_rows
    shop(0) { |ok, report| assert ok; assert_empty report.fetch("diagnostics") }
    shop(2) { |ok, report| refute ok; refute report }
    shop(0, templates: false) { |ok, report| refute ok; refute report }
  end
end
