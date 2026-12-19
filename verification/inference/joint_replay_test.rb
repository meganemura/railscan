# frozen_string_literal: true

# Run with the bf36fee3 library. Conditional heap replay only.
require "sigfactory"
require "minitest/autorun"
require_relative "selector_interval"
require_relative "alias_fixture"

class JointReplayTest < Minitest::Test
  include AliasFixture
  Ticket = Class.new
  J = Inference::JointAlias
  CELLS = {a: Solver::Cell.new(:a), b: Solver::Cell.new(:b)}.freeze

  def setup
    @selectors = [false,true].map do |reverse|
      "def pick(a,b,x) = x ? #{reverse ? 'b' : 'a'} : #{reverse ? 'a' : 'b'}"
    end
    @domain = Inference::AliasFamily::Domain.new([0,1],true,true,
      @selectors.each_with_index.to_h { |s,i| [i,Digest::SHA256.hexdigest(s)] })
    @ast = {}
  end

  def answers(plan)
    worlds = @selectors.each_with_index.map do |source,i|
      dispatch = assumed_closed(source, [:pick])
      entries = plan.sequence.calls.to_h do |c|
        [c.site, dispatch.fetch([:entry, :pick]).with(site: [:caller, c.site])]
      end
      J::World.new(i,source,dispatch,entries)
    end
    J.solve(@domain,worlds,plan.sequence)
  end

  def replay(tuples, edits)
    flow, initial, suffix = @ast[edits] ||= begin
      code = "def probe(c,d,other); a=[Ticket.new]; b=[Ticket.new]; #{edits}; end"
      tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("probe",1,source: code))
      parents = Sigfactory::Project.allocate.send(:parents_of,tree)
      engine = Sigfactory::ReceiverPaths.new(parents, ->(n) { n.type == :send && n.children[1] == :new })
      body = tree.children.last.children
      store = {}
      raise unless engine.send(:replay_prefix, body.take(2), store)
      [engine,store,body.drop(2)]
    end
    !tuples.empty? && tuples.all? do |c,d|
      heap = flow.send(:fork_heap,initial)
      heap[:c] = heap.fetch(c.id)
      heap[:d] = heap.fetch(d.id)
      flow.send(:replay_prefix,suffix,heap) && [:a,:b].none? { |k| heap.fetch(k).unsafe? }
    end
  end

  def test_replay
    counts = Hash.new(0)
    edits = ["c << other; d.pop", "c << other; d.pop(0)", "c.push(other); d.clear",
             "c << other; d.replace([Ticket.new])", "c << other; d.pop; c << other"]
    ["x=x","x=y","z=x; x=y; x=z","x=true","x=nil","b=a","a=b","y=x"].product(
      ["x","y","true","nil"], ["a,b","b,a","a,a","b,b"], ["a,b","b,a","a,a","b,b"]
    ).each do |prefix,flag,args,first|
      src = "def pair(a,b,x,y); c=pick(#{first},x); #{prefix}; d=pick(#{args},#{flag}); end"
      plan = Inference::SelectorInterval.extract(src,CELLS)
      assert_equal [:c,:d], plan.results
      result = answers(plan)
      assert result.settled?
      tuples = result.values
      product = tuples.map(&:first).product(tuples.map(&:last))
      edits.each do |edit|
        clean = @selectors.map do |source|
          runtime = Class.new do
            class_eval(source)
            class_eval(src.sub("; end","; [c,d]; end"))
            class_eval("def run(a,b,x,y,other); c,d=pair(a,b,x,y); #{edit}; end")
          end.new
          [false,true].repeated_permutation(2).map do |x,y|
            a,b = [Ticket.new],[Ticket.new]
            runtime.run(a,b,x,y,:other)
            (a+b).all? { _1.is_a?(Ticket) }
          end.all?
        end.all?
        joint = replay(tuples,edit)
        independent = replay(product,edit)
        refute joint && !clean, [src,edit].inspect
        refute independent && !joint
        counts[[clean,independent,joint]] += 1
      end
    end
    assert_equal({[true,false,true] => 24, [false,false,false] => 2296, [true,true,true] => 240}, counts)
  end
end
