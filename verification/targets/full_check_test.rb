# frozen_string_literal: true

# An invented shop checks the command boundary and the artifact. The
# tests control the exit code without running an application.
require "minitest/autorun"
require "tmpdir"
require_relative "full_check"

class FullCheckTest < Minitest::Test
  def test_the_same_slots_use_only_the_new_signatures
    require_relative "full_parameters"
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(["#{root}/app", "#{root}/spec", "#{root}/sig/sigfactory"])
      source = "#{root}/app/box.rb"
      File.write(source, "class Box; private def wrap(a); end; end")
      signature = "#{root}/sig/sigfactory/box.rbs"
      File.write(signature, "class Box\nprivate def wrap: (String a) -> void\nend")
      baseline = JSON.parse(JSON.generate(FullParameters.count(root)))
      assert_equal 1, baseline.dig("slots", "typed")
      File.write("#{root}/spec/example.rb", "class Example; private def run(b); end; end")
      File.write(signature, <<~RBS)
        class Box
          private def wrap: (untyped a) -> void
        end
        class Example
          private def run: (Integer b) -> void
        end
      RBS
      measure = -> { FullParameters.count(root, tests: true, baseline:) }
      assert_equal({ total: 2, typed: 1, untyped: 1, missing: 0 }, measure.call[:slots])
      assert_equal({ total: 1, typed: 0, untyped: 1, missing: 0 }, measure.call[:same_slots])
      assert_match(/app\/box.rb:1 .*Box#wrap required 0 → untyped/, measure.call.fetch(:losses).fetch(0))
      baseline["typed_slot_ids"] *= 2
      refute measure.call.key?(:losses)
      baseline["typed_slot_ids"].pop
      File.write(source, "class Box; private def wrap(a); a; end; end")
      assert_equal 1, measure.call.dig(:same_slots, :missing)
      assert_empty measure.call.fetch(:losses)
      baseline["slot_ids"] *= 2
      refute measure.call.key?(:same_slots)
      File.unlink(signature)
      assert_nil measure.call
    end
  end

  def shop(status, templates: true, tests: false, measure: false)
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
            echo "{\"check_templates\":$TEMPLATES,\"types_from_bodies\":true,\"check_tests\":$tests}" > .sigfactory/facts.json ;;
          rbs)
            touch generated
            mkdir -p app sig/sigfactory
            echo 'class Box; private def wrap(value); end; end' > app/box.rb
            printf 'class Box\n  private def wrap: (String value) -> void\nend\n' > sig/sigfactory/box.rbs ;;
          check)
            test -f generated
            test "$*" = "exec sigfactory check --json --no-baseline --frozen"
            if test "$STATUS" = 1; then
              echo '{"path":"app/shop.rb","line":2,"column":3,"id":"Ruby::NoMethod","message":"missing price","finding_id":"a"}'
              echo '{"path":"app/shop.rb","line":4,"column":5,"id":"Ruby::NoMethod","message":"missing price","folded_into":"a"}'
              echo '{"path":"test/shop_test.rb","line":6,"column":5,"id":"Ruby::NoMethod","message":"missing price","folded_into":"a"}'
              echo '{"path":"spec/shop_spec.rb","line":8,"column":5,"id":"Ruby::NoMethod","message":"missing price","folded_into":"a"}'
              echo '{"path":"test/cart_test.rb","line":3,"column":1,"id":"Ruby::NoMethod","message":"missing total","finding_id":"b"}'
            fi
            exit "$STATUS" ;;
          *) exit 2 ;;
        esac
      SH
      File.chmod(0o755, "#{dir}/bundle")
      path = "#{dir}/full_check.json"
      env = { "SIGFACTORY_FULL_PARAMETERS" => measure ? "1" : "0", "PATH" => "#{dir}:#{ENV.fetch("PATH")}", "TEMPLATES" => templates.to_s, "STATUS" => status.to_s }
      ok = system(env, RbConfig.ruby, File.join(__dir__, "full_check.rb"), dir, "shop", path, *("--tests" if tests), err: File::NULL)
      yield ok, File.exist?(path) && JSON.parse(File.read(path))
    end
  end

  def test_only_the_full_run_can_supply_a_partial_count
    shop(1, measure: true) do |ok, report|
      assert ok
      assert_equal 1, report.dig("full_parameters", "slots", "typed")
      assert_equal 5, report.fetch("diagnostics").size
    end
    shop(1, tests: true, measure: true) do |ok, report|
      assert ok
      refute report.key?("full_parameters")
      assert_equal 1, report.dig("tests_parameters", "slots", "typed")
      refute report.fetch("tests_parameters").key?("same_slots")
    end
    shop(1) { |ok, report| assert ok; refute report.key?("full_parameters") }
  end

  def test_ambiguous_or_reordered_parameters_are_missing
    require_relative "full_parameters"
    Dir.mktmpdir do |root|
      FileUtils.mkdir_p(["#{root}/lib", "#{root}/sig/sigfactory"])
      File.write("#{root}/lib/box.rb", "class Box; private def wrap(a, b); end; end")
      assert_nil FullParameters.count(root)
      file = "#{root}/sig/sigfactory/box.rbs"
      method = "private def wrap: (String b, untyped a) -> void"
      File.write(file, "class Box\n#{method}\nend")
      assert_equal 2, FullParameters.count(root).dig(:slots, :missing)
      method = "private def wrap: (String a, untyped b) -> void"
      File.write(file, "class Box\n#{method}\nend")
      assert_equal({ total: 2, typed: 1, untyped: 1, missing: 0 }, FullParameters.count(root)[:slots])
      File.write(file, "class Box\n#{method}\n#{method}\nend")
      assert_equal 2, FullParameters.count(root).dig(:slots, :missing)
    end
  end

  def test_every_place_survives_grouping
    shop(1) do |ok, report|
      assert ok
      assert_equal [true, true, "scarp", "shop"], report.values_at("check_templates", "types_from_bodies", "checker", "target_commit")
      assert_equal [2, 4, 6, 8, 3], report.fetch("diagnostics").map { _1.fetch("line") }
      assert_equal 2, report.dig("check", "lines")
      assert_kind_of Integer, report.fetch("seconds")
      refute report.key?("check_tests")
    end
  end

  # With --tests the switch is on and only the places in test/ and spec/
  # count. The first of them folded into a place in app/ takes over its
  # group, so the group keeps one first read.
  def test_the_tests_keep_their_own_places
    shop(1, tests: true) do |ok, report|
      assert ok
      assert report.fetch("check_tests")
      assert_equal [6, 8, 3], report.fetch("diagnostics").map { _1.fetch("line") }
      assert_equal ["a", nil, "b"], report.fetch("diagnostics").map { _1["finding_id"] }
      assert_equal({ "places" => 3, "lines" => 2, "groups" => 2 }, report.fetch("check"))
    end
  end

  def test_only_a_clean_check_can_report_no_rows
    shop(0) { |ok, report| assert ok; assert_empty report.fetch("diagnostics") }
    shop(2) { |ok, report| refute ok; refute report }
    shop(0, templates: false) { |ok, report| refute ok; refute report }
  end
end
