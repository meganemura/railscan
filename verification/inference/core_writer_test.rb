# frozen_string_literal: true
require_relative "core_writer"
require "minitest/autorun"
class CoreWriterTest < Minitest::Test
  def derive(body)
    CoreWriter.declarations(Prism.parse("class T; #{body}; end").value.statements.body.first).map(&:first)
  end
  def test_owners
    assert_equal %w[x= y=],derive("attr_accessor :x, :y")
    assert_empty derive("attr_accessor :x; def x=(v); nil; end")
    assert_empty derive("attr_accessor :x; alias x= something")
    assert_empty derive("attr_accessor :x; undef x=")
    assert_empty derive("attr_accessor :x; prepend M")
    assert_empty derive("attr_accessor *args")
  end
  def test_method_exit
    cls = Class.new { attr_accessor :x }
    obj = cls.new
    assert_nil obj.x
    assert_nil obj.public_send(:x=,nil)
    [false,0,Object.new,[],{}].each do |value|
      assert_same value,obj.public_send(:x=,value)
    end
    cls.class_eval { def x=(value); nil; end }
    assert_nil obj.public_send(:x=,1)
    assert_equal 1,(obj.x=1)
  end
end
