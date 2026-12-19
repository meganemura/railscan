# frozen_string_literal: true
require_relative "super_contract"
require "minitest/autorun"

class SuperContractTest < Minitest::Test
  def derive(body,t="bool")
    tree = Prism.parse("def f(node); #{body}; end")
    assert tree.success?
    SuperContract.branch(tree.value.statements.body.first) { t }
  end
  def test_super_join
    assert_equal [:early_false,"bool"],derive("return false if guard; super")
    assert_nil derive("return nil if guard; super")
    assert_nil derive("return false if guard; super(other)")
    assert_equal [:predicate,"bool"],derive("if c; M.ok?(node); else; super; end")
    assert_nil derive("if c; M.ok?(node); else; super; end","bool?")
    assert_nil derive("if c; M.ok?(node); else; other; end")
    assert_equal :each,derive("if c; node.attribute_nodes.each { use }; else; super; end").first
    assert_nil derive("if c; node.attribute_nodes.each { break 1 }; else; super; end")
    assert_nil derive("if c; node.attribute_nodes.each { return 1 }; else; super; end")
  end
end
