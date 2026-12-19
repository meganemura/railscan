# frozen_string_literal: true
require "minitest/autorun"
require_relative "yield_edge"

class YieldEdgeTest < Minitest::Test
  include YieldEdge

  def edge(prefix, actual = '"key"')
    code = "def wrap(key); #{prefix}; yield self; end; wrap(#{actual}) { 1 }"
    ast = Prism.parse(code)
    raise ast.errors.inspect unless ast.success?
    node, nullable, skipped = sole_yield(*ast.value.statements.body)
    [nullable, skipped] if node
  end

  def test_first_guard
    old = ENV.to_h.slice("PREFIX_EDGE", "NIL_EDGE", "LITERAL_EDGE")
    begin
      ENV["PREFIX_EDGE"] = ENV["NIL_EDGE"] = ENV["LITERAL_EDGE"] = "1"
      assert_equal [false, 0], edge("return nil unless key")
      assert_equal [true, nil], edge("return nil unless key", 'ENV["KEY"]')
      assert_equal [true, nil], edge("key = nil; return nil unless key")
      assert_equal [true, 0], edge("return nil unless key; return nil if stale")
      assert_equal [true, nil], edge("return unless key")
      assert_equal [false, nil], edge("raise unless key")
      assert_nil edge("return other unless key")
      assert_nil edge("yield self")
      assert_nil edge("begin; work; rescue; return nil; end")
      assert_nil edge("return nil unless key", "*args")
      ENV["NIL_EDGE"] = "0"
      assert_nil edge("return nil unless key")
    ensure
      %w[PREFIX_EDGE NIL_EDGE LITERAL_EDGE].each { |k| ENV[k] = old[k] }
    end
  end
end
