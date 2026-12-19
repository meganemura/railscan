# frozen_string_literal: true

require "minitest/autorun"
require_relative "alias_fixture"
require_relative "selector_interval"

class SelectorIntervalTest < Minitest::Test
  include AliasFixture
  I = Inference::SelectorInterval
  J = Inference::JointAlias
  SOURCE = "def pick(a,b,x) = x ? a : b"
  CELLS = {a: Solver::Cell.new(:left), b: Solver::Cell.new(:right)}.freeze

  def program(edit, final = "x")
    "def run(a,b,x,y); c=pick(a,b,x); #{edit}; d=pick(a,b,#{final}); end"
  end

  def solve(plan, origin = plan)
    dispatch = assumed_closed(SOURCE, [:pick])
    domain = Inference::AliasFamily::Domain.new([:one], true, true, {one: Digest::SHA256.hexdigest(SOURCE)})
    entries = origin.sequence.calls.to_h do |c|
      [c.site, dispatch.fetch([:entry, :pick]).with(site: [:caller, c.site])]
    end
    world = J::World.new(:one, SOURCE, dispatch, entries)
    J.solve(domain, [world], plan.sequence)
  end

  def test_reassignments
    exact = 0
    edits = ["", "x=y", "z=x; x=y; x=z", "x=x", "x=true", "x=nil",
             "z=a; a=b; b=z", "a=b", "b=a", "y=x", "x=y; y=x"]
    edits.product(["x","y","true","nil"]).each do |edit,final|
      src = program(edit,final)
      plan = I.extract(src, CELLS)
      assert_equal [:c,:d], plan.results
      runtime = Class.new { class_eval(SOURCE); class_eval(src.sub("; end", "; [c,d]; end")) }.new
      expected = [nil,false,0,Object.new].repeated_permutation(2).map do |x,y|
        runtime.run(*CELLS.values,x,y)
      end.to_set
      answer = solve(plan)
      assert answer.settled?
      assert_equal expected, answer.values, src
      exact += 1 if answer.values.all? { |a,b| a == b }
    end
    assert_equal 5, exact
  end

  def test_stale_and_open_edges
    old = I.extract(program("x=x"), CELLS)
    changed = I.extract(program("x=y"), CELLS)
    assert solve(old).values.all? { |a,b| a == b }
    refute solve(changed).values.all? { |a,b| a == b }
    refute solve(changed,old).settled?
    ["x=binding", "x=opaque(y)", "z=opaque(y)", "x=y if a", "x=c", "x,y=y,x", "c=x", "x=other.pick(a,b,y)",
     "x=pick(a,b,x) { y }", "a << y", "x=yield", "x=@field", "x=!x"].each do |edit|
      plan = I.extract(program(edit), CELLS)
      refute plan && solve(plan).settled?, edit
    end
  end
end
