# frozen_string_literal: true
require_relative "factory_fallback"
require "minitest/autorun"

class FactoryFallbackTest < Minitest::Test
  def node(s)
    tree = Prism.parse(s)
    assert tree.success?
    tree.value.statements.body.first
  end

  def test_caller
    assert_equal "nil",FactoryFallback.domain(node("C.make"))
    assert_equal "::String",FactoryFallback.domain(node('C.make("hello #{x}")'))
    %w[false 1 *xs user].each { |s| assert_nil FactoryFallback.domain(node("C.make(#{s})")) }
    assert_nil FactoryFallback.domain(node("C.make { break }"))
  end

  def test_factory
    assert_equal :x,FactoryFallback.pattern(node('def make(x=nil); new :tag, x || "default"; end'))
    assert_nil FactoryFallback.pattern(node('def make(x=nil); new :tag, x && "default"; end'))
    assert_nil FactoryFallback.pattern(node('def make(x=nil); x=1; new :tag, x || "default"; end'))
  end

  def test_record
    src = "begin; run; rescue ActiveRecord::RecordInvalid => e; C.make(e.record.errors.full_messages.to_sentence); end"
    [src,src.sub("e.record","e&.record"),src.sub("C.make","e=other; C.make"),src.sub("RecordInvalid","RecordNotFound")].each_with_index do |s,i|
      tree = node(s)
      call = tree.breadth_first_search { Prism::CallNode === _1 && _1.name==:make }
      assert_equal i.zero?,!!RescueSentence.derive(call,tree)
    end
  end
end
