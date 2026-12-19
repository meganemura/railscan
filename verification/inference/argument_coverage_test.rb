# frozen_string_literal: true

require "minitest/autorun"
require_relative "argument_coverage"

class ArgumentCoverageTest < Minitest::Test
  def add(graph, context, code)
    node = Prism.parse("def run(flag, x); #{code}; end").value.statements.body.first.body
    graph.add(context, node) do |leaf|
      { "1" => "::Integer", '"s"' => "::String", "x" => "untyped" }[leaf.slice]
    end
  end

  def test_require_all_callers_and_branches
    graph = Inference::ArgumentCoverage.new
    add(graph, :a, 'flag ? 1 : "s"')
    assert graph.export?(required: [:a], closed: true)
    refute graph.export?(required: [:a], closed: false)
    refute graph.export?(required: [:a, :b], closed: true)
    add(graph, :b, 'flag ? 1 : x')
    refute graph.export?(required: [:a, :b], closed: true)
    refute graph.export?(required: [:a], closed: true)
  end

  def test_hidden_alternatives
    ['x', 'flag ? x : 1', '1 if flag', 'x || 1', 'x && 1', '1 unless flag',
     'flag ? (flag ? "s" : x) : 1', 'if flag; 1; elsif x; x; else; 1; end'].each do |code|
      graph = Inference::ArgumentCoverage.new
      add(graph, :a, code)
      refute graph.export?(required: [:a], closed: true), code
    end
  end
end
