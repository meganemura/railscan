# frozen_string_literal: true

require "sigfactory"
require "minitest/autorun"
require_relative "forward_frames"

class ForwardFramesTest < Minitest::Test
  def tree(entry, step = "carry(item, false)")
    source = <<~SRC
      class Chain
        def start(other) = (#{entry})
        def carry(item, flag)
          visit(item) if flag
          item
        end
        def visit(item) = #{step}
      end
    SRC
    Steep::Source.new_parser.parse(Parser::Source::Buffer.new("app.rb", 1, source: source))
  end

  def test_correlated_inputs
    [true, false].repeated_permutation(2) do |a, b|
      ast = tree(%(carry("tea", #{a}); carry(1, #{b})))
      incoming = Set["::Integer", "::String"]
      expected = Set.new
      expected << "::String" if a
      expected << "::Integer" if b
      [Set.new, Set["::String"], Set["::Integer"], incoming].each do |claimed|
        valid = ForwardFrames.check(ast, { "visit" => claimed, "carry" => incoming })
        assert_equal expected == claimed, valid
      end
    end
  end

  def test_cannot_establish_fallthrough
    claims = { "carry" => Set["::String"] }
    refute ForwardFrames.check(tree('carry("tea", true)', "carry(item, true)"), claims)
    refute ForwardFrames.check(tree('carry("tea", other)'), claims)
    refute ForwardFrames.check(tree('carry("tea", true)', "external(item)"), claims)
  end
end
