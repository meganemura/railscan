# frozen_string_literal: true
require_relative "adapter_yield"
require "minitest/autorun"

class AdapterYieldTest < Minitest::Test
  def read(body)
    tree = Prism.parse("class A; Item=Struct.new(:x); def visit; #{body}; end; end")
    assert tree.success?
    cls = tree.value.statements.body.first
    AdapterYield.normal(cls.body.body.last,cls,"::A")
  end
  def test_normal
    assert_equal "::A",read("raise if cancelled; yield self")
    assert_equal "::A::Item",read("yield Item.new(1)")
    assert_nil read("yield Other.new(1)")
    assert_nil read("yield self; yield self")
    assert_nil read("return 1 if stopped; yield self")
    assert_nil read("yield self rescue nil")
    assert_nil read("yield self; true")
  end
end
