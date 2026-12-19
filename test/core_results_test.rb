# frozen_string_literal: true

require "minitest/autorun"
require "tempfile"
require "fileutils"
require "sigfactory/core_results"
require "sigfactory/core_ivar"

class CoreResultsTest < Minitest::Test
  def make_decision(owner: "::Foo", name: "bar", singleton: false, type: "::Integer", reason: nil, pure: true)
    Sigfactory::Results::Decision.new(
      owner: owner, name: name, singleton: singleton, type: type, reason: reason, pure: pure
    )
  end

  def with_env(overrides)
    saved = {}
    overrides.each do |k, v|
      saved[k] = ENV.key?(k) ? ENV[k] : :__absent__
      v.nil? ? ENV.delete(k) : ENV[k] = v
    end
    yield
  ensure
    saved.each do |k, v|
      v == :__absent__ ? ENV.delete(k) : ENV[k] = v
    end
  end

  def with_fake_checker(stdout:, exit_code: 0)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "fake-core-checker.sh")
      File.write(path, "#!/bin/sh\n#{stdout.empty? ? '' : "cat <<'EOF'\n#{stdout}\nEOF\n"}exit #{exit_code}\n")
      FileUtils.chmod(0o755, path)
      yield path
    end
  end

  def test_fails_closed_when_checker_unset
    decisions = [make_decision(type: "::Integer"), make_decision(name: "baz", type: nil, reason: "rounds reason")]
    with_env("SIGFACTORY_CORE_CHECKER" => nil) do
      out = Sigfactory::CoreResults.gate(decisions, { "a.rb" => "class Foo; def bar; 1; end; end" })
      assert_nil out[0].type
      assert_includes out[0].reason, "checker unavailable"
      refute out[0].pure
      assert_nil out[1].type
      assert_equal "rounds reason", out[1].reason
    end
  end

  def test_fails_closed_when_checker_exits_nonzero
    decisions = [make_decision(type: "::Integer")]
    with_fake_checker(stdout: "", exit_code: 1) do |path|
      with_env("SIGFACTORY_CORE_CHECKER" => path) do
        out = Sigfactory::CoreResults.gate(decisions, { "a.rb" => "class Foo; def bar; 1; end; end" })
        assert_nil out[0].type
        assert_includes out[0].reason, "checker failed"
        refute out[0].pure
      end
    end
  end

  def test_four_comparison_outcomes
    json = JSON.generate({
      "rule" => "result",
      "results" => [
        { "klass" => "Foo", "method" => "agree", "types" => ["int"] },
        { "klass" => "Foo", "method" => "refused", "types" => nil },
        { "klass" => "Foo", "method" => "disagree", "types" => ["str"] },
        { "klass" => "Foo", "method" => "rounds_untyped", "types" => ["int"] }
      ]
    })
    decisions = [
      make_decision(name: "agree", type: "::Integer"),
      make_decision(name: "refused", type: "::Integer"),
      make_decision(name: "disagree", type: "::Integer"),
      make_decision(name: "rounds_untyped", type: nil, reason: "rounds untyped", pure: false)
    ]
    with_fake_checker(stdout: json) do |path|
      with_env("SIGFACTORY_CORE_CHECKER" => path) do
        out = Sigfactory::CoreResults.gate(decisions, { "a.rb" => "class Foo; end" })
        # 1. rounds typed + Lean agrees -> keep
        assert_equal "::Integer", out[0].type
        # 2. rounds typed + Lean refused -> withdraw
        assert_nil out[1].type
        assert_includes out[1].reason, "refused by Lean checker"
        # 3. rounds typed + Lean disagrees -> withdraw
        assert_nil out[2].type
        assert_includes out[2].reason, "differs from rounds"
        # 4. rounds untyped + Lean typed -> stay untyped (never adds a type)
        assert_nil out[3].type
        assert_equal "rounds untyped", out[3].reason
      end
    end
  end

  def test_union_order_does_not_matter
    json = JSON.generate({
      "rule" => "result",
      "results" => [
        { "klass" => "Foo", "method" => "both", "types" => ["str", "int"] }
      ]
    })
    decisions = [make_decision(name: "both", type: "::Integer | ::String")]
    with_fake_checker(stdout: json) do |path|
      with_env("SIGFACTORY_CORE_CHECKER" => path) do
        out = Sigfactory::CoreResults.gate(decisions, { "a.rb" => "class Foo; end" })
        assert_equal "::Integer | ::String", out[0].type
      end
    end
  end

  def test_singleton_method_withdrawn
    json = JSON.generate({
      "rule" => "result",
      "results" => [
        { "klass" => "Foo", "method" => "build", "types" => ["int"] }
      ]
    })
    decisions = [make_decision(name: "build", singleton: true, type: "::Integer")]
    with_fake_checker(stdout: json) do |path|
      with_env("SIGFACTORY_CORE_CHECKER" => path) do
        out = Sigfactory::CoreResults.gate(decisions, { "a.rb" => "class Foo; end" })
        assert_nil out[0].type
        assert_includes out[0].reason, "singleton methods not proved"
        refute out[0].pure
      end
    end
  end

  def test_ivar_and_results_share_drop_only_comparison
    accepted = { ["Foo", "x"] => ["int"] }
    var = Sigfactory::Results::Variable.new(owner: "::Foo", name: "x", type: "::String", reason: nil)
    dec = make_decision(owner: "::Foo", name: "x", type: "::String")

    out_var = Sigfactory::CoreIvar.decide(var, accepted)
    out_dec = Sigfactory::CoreResults.decide(dec, accepted)

    assert_nil out_var.type
    assert_nil out_dec.type
    assert_equal out_var.reason.delete_prefix("core_ivar: "), out_dec.reason.delete_prefix("core_results: ")
  end
end
