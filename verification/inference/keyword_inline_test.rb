# frozen_string_literal: true
require "minitest/autorun"
require_relative "keyword_inline"

class KeywordInlineTest < Minitest::Test
  def read(source)
    tree = Prism.parse(source)
    raise tree.errors.inspect unless tree.success?
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    KeywordInline.fields(nodes.grep(Prism::CallNode).find { _1.name == :new },nodes)
  end

  def test_adjacent
    assert_equal({"name"=>"::String"},read('Item.new(**{name: "x"})'))
    assert_equal({"id"=>"::Integer | ::String"},read('x = flag ? {id: "1"} : {id: 1}; Item.new(**x)'))
    [
      'Item.new(**{})', 'Item.new(**{id: x})', 'Item.new(**{id: 1, id: 2})',
      'Item.new(**{id: 1, **other})', 'Item.new(**{id: 1}, id: 2)',
      'x = {id: 1}; y = x; y.clear; Item.new(**x)',
      'x = flag ? {id: "1"} : {name: 1}; Item.new(**x)',
      'x = {id: 1}; x[:id] = input; Item.new(**x)',
      'x = {id: 1}; Item.new(**x) {}', 'Item.new(**{"name" => 1})'
    ].each { |source| assert_nil read(source),source }
  end
end
