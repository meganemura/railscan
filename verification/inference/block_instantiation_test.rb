# frozen_string_literal: true
require_relative "terminal_scan"
require "minitest/autorun"

class BlockInstantiationTest < Minitest::Test
  def summarize(owner,s)
    BlockInstantiation.summarize(RBS::Parser.parse_method_type(s),owner)
  end
  def test_independent_binders
    start = summarize("A","[T] () { (B) -> T } -> T")
    real = summarize("B","() { (C) -> void } -> Response")
    fake = summarize("B","[T] () { (C) -> T } -> T")
    assert_equal %w[Response Response],BlockInstantiation.instantiate([start,real],"String")
    assert_equal %w[Array Array],BlockInstantiation.instantiate([start,fake],"Array")
    assert_nil BlockInstantiation.instantiate([start,fake],nil)
    assert_nil BlockInstantiation.instantiate([start,start],"Array")
    assert_nil summarize("A","[T] (T) { (B) -> T } -> T")
    assert_nil summarize("A","[T] () { (B) -> String } -> T")
  end
  def test_metadata
    test = lambda do |s|
      tree = Prism.parse(s).value
      call = tree.breadth_first_search { |x| Prism::CallNode === x && x.name==:set }
      TerminalScan.inspect_site(tree,call,%w[code body])
    end
    assert test.call('set url, body: {}.to_json')
    assert test.call('[{title: 1}].each { |m| set url, **m }')
    assert_nil test.call('[{body: 1}].each { |m| set url, **m }')
    assert_nil test.call('set url, **m')
    assert_nil test.call('set url, code: false')
  end
end
