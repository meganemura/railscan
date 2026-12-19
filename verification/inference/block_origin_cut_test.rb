# frozen_string_literal: true
require_relative "block_origin_cut"
require "minitest/autorun"

class BlockOriginCutTest < Minitest::Test
  def test_coverage
    tree = Prism.parse("a.run(input) { |v| v.step }")
    node = tree.value.statements.body.first
    change = ->(p,n) { [[p,n.location.start_offset,n.location.end_offset,n.name.to_s],nil,nil] }
    child = node.block.body.body.first
    items = [change.call("a",child),change.call("b",child),change.call("a",node),change.call("a",node.arguments.arguments.first)]
    held = BlockOriginCut.classify(node,{"dispatch"=>items},"a",%w[A.run B#run])
    assert_equal [items.first.first],held.map { _1[:key] }
  end
end
