# frozen_string_literal: true

# Keep required targets fixed when a correct but incomplete witness is replayed.
require "minitest/autorun"
require_relative "../../lib/sigfactory/tree_digest"
require_relative "dispatch_graph"

class DispatchGraphTest < Minitest::Test
  G = Inference::DispatchGraph

  def body(owner, source)
    program = Prism.parse(source)
    raise unless program.success?
    node = program.value.statements.body.fetch(0)
    digest = Sigfactory::TreeDigest.of(node, program.source.encoding)
    terms = node.body.body.map do |value|
      value = value.value if value.is_a?(Prism::InstanceVariableWriteNode)
      case value
      when Prism::TrueNode, Prism::FalseNode then value.slice
      when Prism::CallNode then G::Site.new(value.location.start_offset, value.name, !value.receiver)
      else raise
      end
    end
    G::Body.new("#{owner}##{node.name}", digest, terms)
  end

  def id(body) = [body.key, body.digest]

  def setup
    @wrap = body("Base", "def wrap; leaf; end")
    @left = body("Left", "def leaf; true; end")
    @right = body("Right", "def leaf; @flag = true; end")
    @site = [*id(@wrap), @wrap.terms.first]
    @targets = [id(@left), id(@right)]
    @graph = G.new([@wrap, @left, @right])
  end

  def decide(targets: @targets, required: @targets, stable: true, complete: true, graph: @graph)
    facts = { @site => G::Evidence.new(targets, complete, stable) }
    graph.solve(facts, required: { @site => required }).fetch(id(@wrap))
  end

  def test_same_candidate_three_distinct_proofs
    assert_equal "9a4e8a37", @wrap.digest[0, 8]
    full = decide
    partial = decide(targets: @targets.take(1))
    unknown = decide(required: nil)
    [full, partial, unknown].each { assert_equal Set["true"], _1.proposal.values }
    assert_equal "true", full.result
    assert_nil partial.result
    assert_nil unknown.result
    assert_includes partial.checked.gaps, [:missing_witness, @site, id(@right)]
    assert_includes unknown.checked.gaps, [:unknown_domain, @site]
  end

  def test_replacement_and_disagreement
    replacement = body("Right", "def leaf; false; end")
    changed = G.new([@wrap, @left, replacement])
    assert_nil decide(graph: changed).result
    new_targets = [id(@left), id(replacement)]
    assert_nil decide(graph: changed, targets: new_targets, required: new_targets).result
    assert_nil decide(stable: :yes).result
    assert_nil decide(complete: false).result
    assert_nil decide(targets: @targets * 2).result
    assert_nil decide(required: []).result
    assert_nil decide(graph: G.new([@wrap, @left, @right, @right])).result
  end

  def test_a_correct_value_from_another_method_is_no_witness
    unrelated = body("Right", "def other; true; end")
    ids = [id(@left), id(unrelated)]
    assert_nil decide(graph: G.new([@wrap, @left, unrelated]), targets: ids, required: ids).result
    unknown = @right.with(terms: ["untyped"])
    assert_nil decide(graph: G.new([@wrap, @left, unknown])).result
  end

  def test_unstable_dispatch_retracts_a_seeded_cycle_and_its_caller
    edge = G::Site.new(10, :wrap, true)
    back = G::Body.new("Right#leaf", "cycle", [edge])
    caller = G::Body.new("Other#outer", "outer", [edge])
    graph = G.new([@wrap, @left, back, caller])
    domains = { @site => [id(@left), id(back)], [*id(back), edge] => [id(@wrap)],
                [*id(caller), edge] => [id(@wrap)] }
    facts = domains.transform_values { G::Evidence.new(_1.dup, true, true) }
    full = graph.solve(facts, required: domains)
    assert_equal "true", full.fetch(id(caller)).result
    changed = facts.merge([*id(back), edge] => G::Evidence.new([id(@wrap)], true, false))
    denied = graph.solve(changed, required: domains)
    [@wrap, back, caller].each do |member|
      assert_equal Set["true"], denied.fetch(id(member)).proposal.values
      assert_nil denied.fetch(id(member)).result
    end
    assert_equal "true", denied.fetch(id(@left)).result
  end
end
