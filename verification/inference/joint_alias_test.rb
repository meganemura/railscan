# frozen_string_literal: true

require "minitest/autorun"
require_relative "alias_fixture"
require_relative "joint_alias"

class JointAliasTest < Minitest::Test
  include AliasFixture
  J = Inference::JointAlias
  A = Solver::Cell.new(:a)
  B = Solver::Cell.new(:b)
  X = J::Gate.new(:x)
  Y = J::Gate.new(:y)

  def setup
    @worlds = [false,true].map do |swap|
      source = <<~RUBY
        def pick(a,b,f) = f ? #{swap ? 'b' : 'a'} : #{swap ? 'a' : 'b'}
        def loop_a(a,b,f) = f ? loop_b(a,b,false) : pick(a,b,false)
        def loop_b(a,b,f) = f ? loop_a(a,b,false) : pick(a,b,true)
      RUBY
      dispatch = assumed_closed(source, [:pick, :loop_a, :loop_b])
      entries = [:pick, :loop_a, :loop_b].each_with_index.to_h do |name,i|
        [i,dispatch.fetch([:entry,name]).with(site: [:caller,i])]
      end
      J::World.new(swap, source, dispatch, entries)
    end
    digests = @worlds.to_h { |w| [w.receiver, Digest::SHA256.hexdigest(w.source)] }
    @domain = Inference::AliasFamily::Domain.new([false,true],true,true,digests)
    @seq = J::Sequence.new([J::Call.new(0,:pick,[A,B,X]),J::Call.new(1,:loop_a,[A,B,X])],true,true)
  end

  def test_joint_results
    exact = 0
    product = 0
    runtimes = @worlds.map { |w| Class.new { class_eval(w.source) }.new }
    choices = [A,B].repeated_permutation(2).to_a.product([X,Y,true,false])
    choices.product(choices).each do |(pair,g),(other,h)|
      calls = @seq.calls.zip([pair+[g],other+[h]]).map { |c,args| c.with(args:) }
      expected = Set.new
      runtimes.each do |runtime|
        [false,true].repeated_permutation(2) do |x,y|
          env = {X => x, Y => y}
          expected << calls.map { |c| runtime.public_send(c.name, *c.args.map { env.fetch(_1,_1) }) }
        end
      end
      result = J.solve(@domain,@worlds,@seq.with(calls:))
      assert result.settled?
      assert_equal expected,result.values
      # After the first result receives a foreign element and the second
      # pops one, both arrays are clean iff the identities coincide.
      exact += 1 if result.values.all? { |a,b| a == b }
      product += 1 if result.values.map(&:first).product(result.values.map(&:last)).all? { |a,b| a == b }
    end
    assert_equal [44,32], [exact,product]
  end

  def test_only_split_demanded_arguments
    gates = Array.new(24) { |i| J::Gate.new(i) }
    unused = Array.new(gates.size) { |i| "z#{i}" }
    source = "def pick(a,b,#{unused.join(',')},f) = f ? a : b"
    dispatch = assumed_closed(source, [:pick])
    entries = [0,1].to_h { |i| [i,dispatch.fetch([:entry,:pick]).with(site: [:caller,i])] }
    world = J::World.new(:only,source,dispatch,entries)
    domain = Inference::AliasFamily::Domain.new([:only],true,true,{only: Digest::SHA256.hexdigest(source)})
    calls = [0,1].map { |i| J::Call.new(i,:pick,[A,B,*gates,X]) }
    result = J.solve(domain,[world],@seq.with(calls:),budget: 3)
    assert_equal Set[[A,A],[B,B]], result.values
    assert result.settled?
  end

  def test_retract
    first = @worlds.first
    damaged = [first.with(entries: {}),first.with(source: first.source+"\n"),
               first.with(entries: first.entries.merge(0 => first.entries[1])),
               first.with(dispatch: first.dispatch.reject { |k,_| k.first == :loop_a })]
    damaged.each do |w|
      refute J.solve(@domain,[w,@worlds.last],@seq).settled?
    end
    refute J.solve(@domain,@worlds.take(1),@seq).settled?
    refute J.solve(@domain,@worlds,@seq,budget: 1).settled?
    refute J.solve(@domain,@worlds,@seq.with(stable_inputs: false)).settled?
    refute J.solve(@domain,@worlds,@seq.with(pure_interval: false)).settled?
    assert J.solve(@domain,@worlds,@seq).settled?
  end
end
