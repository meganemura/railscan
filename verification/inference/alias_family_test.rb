# frozen_string_literal: true

require "minitest/autorun"
require_relative "alias_fixture"
require_relative "alias_family"

class AliasFamilyTest < Minitest::Test
  include AliasFixture
  Family = Inference::AliasFamily
  A = Solver::Cell.new(:left)
  B = Solver::Cell.new(:right)

  def world(receiver, source)
    Family::World.new(receiver, source, assumed_closed(source, [:route, :select_cell]))
  end

  def closed_fixture(required, worlds)
    digests = worlds.to_h { |w| [w.receiver, Digest::SHA256.hexdigest(w.source)] }
    Family::Domain.new(required, true, true, digests)
  end

  def test_correlated_self
    routing = ["def route(a,b) = select_cell(a,b)", "def route(a,b) = select_cell(b,a)"]
    selectors = ["def select_cell(a,b) = b", "def select_cell(a,b) = a"]
    counts = Hash.new(0)
    [0, 1].repeated_permutation(4) do |i, j, k, l|
      worlds = [world(:parent, [routing[i], selectors[j]].join("\n")),
                world(:child, [routing[k], selectors[l]].join("\n"))]
      domain = closed_fixture([:parent, :child], worlds)
      exact = Family.solve(domain, worlds, :route, [A, B])
      assert exact.settled?
      actual = worlds.map do |w|
        receiver = Object.new
        receiver.singleton_class.class_eval(w.source)
        receiver.route(A, B)
      end.to_set
      assert_equal actual, exact.values
      independent = [i, k].product([j, l]).map { |x, y| x == y ? B : A }.to_set
      assert actual.subset?(independent)
      counts[[independent.one?, exact.values.one?]] += 1
    end
    assert_equal({[true, true] => 4, [false, true] => 4, [false, false] => 8}, counts)
  end

  def test_unknown_receivers_and_overrides_retract
    route = "def route(a,b,c) = c ? select_cell(a,b,false) : b"
    select = "def select_cell(a,b,c) = c ? route(a,b,false) : b"
    base = world(:base, [route, select].join("\n"))
    child = world(:child, ["def route(a,b,c) = a", select].join("\n"))
    leaf = world(:leaf, [route, "def select_cell(a,b,c) = a"].join("\n"))
    worlds = [base, child, leaf]
    domain = closed_fixture([:base, :child, :leaf], worlds)
    solve = ->(d, ws) { Family.solve(d, ws, :route, [A, B, :external]) }
    assert_equal Set[A,B], solve.call(domain, worlds).values
    [[base], [base, base, child], worlds + [leaf], [base, child, leaf.with(dispatch: {})]].each do |bad|
      refute solve.call(domain, bad).settled?
    end
    refute solve.call(domain.with(complete: false), worlds).settled?
    refute solve.call(domain.with(stable: false), worlds).settled?
    refute solve.call(domain, [base, child, leaf.with(source: base.source)]).settled?
    refute solve.call(domain, [base, child, world(:leaf, base.source)]).settled?
    refute solve.call(domain, [base, leaf.with(receiver: :child), child.with(receiver: :leaf)]).settled?
  end
end
