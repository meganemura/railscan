# frozen_string_literal: true

require "minitest/autorun"
require_relative "alias_fixture"

class AliasFramesTest < Minitest::Test
  include AliasFixture
  A = Solver::Cell.new(0)
  B = Solver::Cell.new(1)

  def solver(source, names = [:f, :g], budget: 256)
    Solver.new(source, dispatch: assumed_closed(source, names), budget:)
  end

  def test_mutually_recursive_projections
    totals = Hash.new(0)
    %w[a b].repeated_permutation(6).each do |x, y, q, r, s, t|
      source = "def f(a,b,c) = c ? g(#{x},#{y},false) : #{q}\ndef g(a,b,c) = c ? f(#{r},#{s},false) : #{t}"
      engine = solver(source)
      receiver = Object.new
      receiver.singleton_class.class_eval(source)
      [:f, :g].product([false, true, :external], [A, B]).each do |name, gate, second|
        result = engine.solve(name, [A, second, gate])
        assert result.settled?, source
        actual = (gate == :external ? [true, false] : [gate]).map do |flag|
          left = []
          right = second == A ? left : []
          receiver.public_send(name, left, right, flag) << :outside
          left.empty? ? B : A
        end
        assert_equal actual.to_set, result.values, source
        totals[result.values == Set[A] ? :must : (result.values.include?(A) ? :may : :disjoint)] += 1
      end
    end
    assert_equal({must: 544, may: 64, disjoint: 160}, totals)
  end

  def test_same_external_predicate_survives_forwarding
    args = [A, B, :external]
    repeated = "def f(a,b,c) = c ? (c ? a : b) : a"
    same = "def f(a,b,c) = g(a,b,c,c)\ndef g(a,b,x,y) = x ? (y ? a : b) : a"
    different = "def f(a,b,c,d) = g(a,b,c,d)\ndef g(a,b,x,y) = x ? (y ? a : b) : a"
    [repeated, same].each do |source|
      result = solver(source).solve(:f, args)
      assert result.settled?
      assert_equal Set[A], result.values
    end
    assert_equal Set[A, B], solver(different).solve(:f, args + [:external]).values
    cycle = "def f(a,b,c) = c ? f(a,b,c) : a"
    answer = solver(cycle).solve(:f, args)
    refute answer.settled?
    assert_equal Set[A], answer.values
    assert_equal :ungrounded, answer.gaps.first.first
    refute solver("def f(a,b,c) = c ? c : a").solve(:f, args).settled?
    assert solver("def f(a,b,c) = a", budget: 1).solve(:f, args).settled?
  end

  def test_recheck_each_call_before_reusing_a_frame
    source = "# 根拠\ndef f(a,b,c) = c ? g(a,b,c) : g(a,b,c)\ndef g(a,b,c) = a"
    evidence = assumed_closed(source, [:f, :g])
    first, second = evidence.keys.select { |name, _| name == :f }.sort
    args = [A, B, :external]
    assert Solver.new(source, dispatch: evidence).solve(:f, args).settled?
    witness = evidence.fetch(second)
    [nil, evidence.fetch(first), witness.with(target: :f), witness.with(definition: 0),
     witness.with(source: "changed"), witness.with(complete: false), witness.with(stable: false),
     witness.with(complete: :unknown)].each do |invalid|
      engine = Solver.new(source, dispatch: evidence.merge(second => invalid))
      answer = engine.solve(:f, args)
      refute answer.settled?
      assert_includes answer.gaps, [:unverified_call, second]
      assert engine.solve(:f, [A, B, true]).settled?
    end
    refute Solver.new(source, dispatch: { f: Digest::SHA256.hexdigest(source) }).solve(:f, args).settled?
  end

  def test_rejects_opaque_or_stale_paths
    source = "def f(a,b,c) = c ? g(b,a,false) : a\ndef g(a,b,c) = a"
    args = [A, B, :external]
    refute solver(source, [:f]).solve(:f, args).settled?
    refute solver(source, budget: 1).solve(:f, args).settled?
    refute Solver.new(source + " ", dispatch: assumed_closed(source, [:f])).solve(:f, args).settled?
    assert_raises(Solver::Unsupported) { solver(source + "\ndef g(a,b,c) = b") }
    ["a << b", "g(a,b,c)", "b.clear", "yield", "send(:f,a,b,c)", "binding",
     "unseen(a,b,c)", "c", "super", "a.dup", "(@held = a; b)"].each do |body|
      refute solver("def f(a,b,c) = #{body}").solve(:f, args).settled?, body
    end
    refute solver("def f(a,b,c) = g(b,a,c)\ndef g(a,b,c) = f(a,b,c)").solve(:f, args).settled?
  end
end
