# frozen_string_literal: true

# Only expressions built from the fixed fixture alphabet execute here.
require "minitest/autorun"
require "hegel"
require_relative "truth_flow"
require_relative "string_exits"

class TruthFlowTest < Minitest::Test
  include Hegel::Syntax::Methods
  T = Inference::TruthFlow

  def method_node(source)
    program = Prism.parse(source)
    raise program.errors.inspect unless program.success?
    program.value.statements.body.first
  end

  def exits(expression)
    T.analyze(method_node("def check(x); #{expression}; end"))
  end

  def test_partial_information_selects_only_the_normal_arm
    assert_equal ["::String"], exits('(x || 1) ? "item" : x')
    assert_equal ["::Integer"], exits('(x && nil) ? x : 1')
    assert_equal %w[nil false], exits("x && false")
    assert_equal ["::String"], exits('return "ok" if x || 1; x')
    assert_equal ["::Integer"], exits('return 1 unless x && nil; x')
    assert_equal T::UNKNOWN, exits("!x")
    assert_equal ["::String"], exits('"item #{x}"')
    assert_nil exits('x.each { return 0 }; "ok"')
    assert_nil exits('eval(x); "ok"')
    assert_nil exits('return *x')
    assert_nil exits('begin; "item"; ensure; return 2; end')
    assert_nil exits('"item #{return 1 if x}"')
  end

  def test_all_observed_exits_are_covered
    Hegel.test(test_cases: 80, seed: 51) do |tc|
      expr = "x"
      atoms = ["nil", "true", "false", "1", '"a"', "x"]
      3.times do
        atom = atoms[tc.draw(integers(min_value: 0, max_value: atoms.size - 1))]
        expr = ["(#{expr} && #{atom})", "(#{expr} || #{atom})",
                "(#{expr} ? #{atom} : x)"][tc.draw(integers(min_value: 0, max_value: 2))]
      end
      values = exits(expr)
      fixture = Class.new
      fixture.class_eval("def check(x); #{expr}; end")
      [false, nil, true, 0, "", Object.new].each do |input|
        value = fixture.new.check(input)
        type = case value
               when nil then "nil"
               when false then "false"
               when true then "true"
               else "::#{value.class}"
               end
        assert values.include?(type) || (value && values.include?(:truthy)), expr
      end
    end
  end

  def test_all_leave_predecessors_are_required
    checker = Inference::StringExits
    literal = [:putobject, "ok"]
    assert checker.check([literal, 2, :RUBY_EVENT_RETURN, [:leave]])
    refute checker.check([literal, :label_8, [:leave]])
    refute checker.check([literal, [:leave], [:putnil], [:leave]])
    refute checker.check([[:putobject, :symbol], [:leave]])
    refute checker.check([[:concatstrings, 0], [:leave]])
    refute checker.check([[:throw, 1], literal, [:leave]])
    refute checker.check([literal])
    ['"a#{x}"', 'return false if x; "a#{x}"', 'x ? "a#{x}" : 1'].each_with_index do |body, index|
      source = "def check(x); #{body}; end"
      proof = checker.new(source, "cart.rb").proof(method_node(source))
      assert_equal index.zero?, !!proof
    end
  end
end
