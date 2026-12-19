# frozen_string_literal: true

# Run with -I<ca4e4d9a checkout>/lib. This is a conditional comparison
# on an isolated closed family, never an authority for dispatch facts.
require "sigfactory"
require "minitest/autorun"
require_relative "alias_fixture"

class AliasReplayTest < Minitest::Test
  include AliasFixture
  A = Solver::Cell.new(:a)
  B = Solver::Cell.new(:b)

  def setup
    @programs = {}
  end

  def program(name, gate, second, deletion)
    @programs[[name, gate, second, deletion]] ||= begin
      prep = deletion ? "a << other" : "nil"
      operation = deletion ? "c.pop" : "c << other"
      flag = gate == :external ? "flag" : gate.to_s
      code = <<~RUBY
        def run(other, flag)
          a = [Ticket.new]
          b = [Ticket.new]
          #{prep}
          c = #{name}(a, #{second.id}, #{flag})
          #{operation}
          a.each { |x| consume(x) }
        end
      RUBY
      tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("alias", 1, source: code))
      parents = Sigfactory::Project.allocate.send(:parents_of, tree)
      read = parents.keys.find { _1.type == :send && _1.children[1] == :consume }.children.last
      flow = Sigfactory::ReceiverPaths.new(parents, ->(n) { n.type == :send && n.children[1] == :new })
      body = tree.children.last.children
      store = {}
      raise unless flow.send(:replay_prefix, body.take(3), store)
      [flow, store, body.fetch(4), flow.lost?(read)]
    end
  end

  def safe?(answer, flow, initial, edit)
    return false unless answer.settled?
    answer.values.all? do |cell|
      branch = flow.send(:fork_heap, initial)
      branch[:c] = branch.fetch(cell.id)
      flow.send(:append_effect, edit, branch, true)
      !branch.fetch(:a).unsafe?
    end
  end

  def test_alias_conditioned_mutations
    counts = Hash.new(0)
    %w[a b].repeated_permutation(6).each do |x, y, q, r, s, t|
      source = "def f(a,b,c) = c ? g(#{x},#{y},false) : #{q}\ndef g(a,b,c) = c ? f(#{r},#{s},false) : #{t}"
      dispatch = assumed_closed(source, [:f, :g])
      engine = Solver.new(source, dispatch:)
      receiver = Object.new
      receiver.singleton_class.class_eval(source)
      [:f, :g].product([false, true, :external], [A, B], [false, true]).each do |name, gate, second, deletion|
        answer = engine.solve(name, [A, second, gate])
        flow, initial, edit, lost = program(name, gate, second, deletion)
        before = initial.transform_values { [_1.floor, _1.unsafe?] }
        accepted = safe?(answer, flow, initial, edit)
        assert_equal before, initial.transform_values { [_1.floor, _1.unsafe?] }
        actual = (gate == :external ? [true, false] : [gate]).map do |flag|
          a = [:ticket]
          b = second == A ? a : [:ticket]
          a << :foreign if deletion
          c = receiver.public_send(name, a, b, flag)
          deletion ? c.pop : c << :foreign
          a.all? { _1 == :ticket }
        end
        assert_equal actual.all?, accepted, [source, name, gate, second, deletion].inspect
        counts[[deletion, !lost, accepted]] += 1
        opaque = Solver.new(source, dispatch: {}).solve(name, [A, second, gate])
        refute safe?(opaque, flow, initial, edit)
      end
    end
    assert_equal({[false, false, false] => 608, [true, false, true] => 544,
                  [false, false, true] => 160, [true, false, false] => 224}, counts)
  end
end
