# frozen_string_literal: true

# Exercise the same local binding on both sides of each control edge.
require "minitest/autorun"
require "hegel"
require_relative "local_flow"

class LocalFlowTest < Minitest::Test
  def exits(body)
    program = Prism.parse("def check(x); #{body}; end")
    assert program.success?, program.errors.inspect
    Inference::LocalFlow.new.analyze(program.value.statements.body.first)
  end

  def test_unknown_class_can_still_control_the_next_branch
    assert_equal ["::Integer"], exits('v = x || "fallback"; v ? 1 : x')
    assert_equal ["::String"], exits('v = x && nil; v ? x : "ok"')
    assert_equal ["::String"], exits('v = nil; v ||= "ok"; v')
    assert_equal ["::String"], exits('x ||= "ok"; return "ok" if x; 1')
    assert_equal ["::Integer"], exits('v = 1; x && (v = 2); v')
    assert_equal ["::String"], exits('if x; return "a"; else; v = "b"; end; v')
    assert_equal ["::String"], exits('v = x; if v; "yes"; elsif v; x; else "no"; end')
  end

  def test_mutations_and_skipped_initialization
    assert_equal ["::String", "::Integer"].sort, exits('v = 1; x && (v = "s"); v').sort
    assert_equal ["nil", "::Integer"].sort, exits('v = nil; @memo ||= (v = 1); v').sort
    ['v = 1 if x; v', 'v = 1; v = x; v', 'v = 1; f(v = x); v',
     'v = 1; v, = x; v', 'v = 1; "#{v = x}"; v', 'v = 1; for v in x; end; v',
     'v = nil; later = -> { v = x } if (v = 1); v = 2; later.call; v',
     'v = 1; [x].each { |y| v = y }; v', 'v = 1; v += x; v'].each do |body|
      assert_includes exits(body), :truthy, body
    end
    assert_nil exits('v = 1; eval(x); v')
  end
end


# Differential test of a fixed, side-effect-free Ruby fragment. Neither
# application nor gem text is evaluated.
class LocalFlowOracleTest < Minitest::Test
  include Hegel::Syntax::Methods

  def test_concrete_runs_are_in_the_summary
    steps = ['v = x', 'v = 1', 'v = nil', 'v = false', 'v = "s"', 'v ||= 2', 'v &&= x',
             'v = "a" if x', 'v = x unless v', 'v = nil if v', 'x && (v = 1)',
             'x || (v = false)', 'if v; v = x; else; v = 1; end', 'return v unless x',
             'v ||= (x && 3)', 'v &&= (x || 4)', 'v = (v ? 0 : "no")']
    Hegel.test(test_cases: 150, seed: 42) do |tc|
      seq = Array.new(5) { steps.fetch(tc.draw(integers(min_value: 0, max_value: steps.size - 1))) }
      source = "def run(x); v = nil; #{seq.join('; ')}; v; end"
      method = Prism.parse(source).value.statements.body.first
      exits = Inference::LocalFlow.new.analyze(method)
      fixture = Class.new
      fixture.class_eval(source)
      [true, false, nil, "sample", 0, :open].each do |x|
        result = fixture.new.run(x)
        label = case result
                when true then "true"
                when false then "false"
                when nil then "nil"
                else "::#{result.class}"
                end
        assert exits.include?(label) || (result && exits.include?(:truthy)), [source, x, exits, result].inspect
      end
    end
  end
end
