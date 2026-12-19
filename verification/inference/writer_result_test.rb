# frozen_string_literal: true

require "minitest/autorun"
require_relative "writer_result"

class WriterResultTest < Minitest::Test
  def infer(body)
    source = "def run(obj, x); #{body}; end"
    node = Prism.parse(source).value.statements.body.first
    frame = Inference::StringExits.new(source, "fixture.rb").frame(node)
    Inference::WriterResult.projection(node, frame)
  end

  def test_written_value_survives_arbitrary_writer_result
    receiver = Class.new do
      def []=(_key, _value)
        :different
      end
    end.new
    assert_equal [:argument, 1], infer("obj[0] = x")
    assert_equal [:argument, 1], infer("obj.field = x")
    assert_equal [:literal, "true"], infer("obj[0] = true")
    assert_equal [:literal, "::String"], infer('obj.field = "s"')
    [nil, false, 7, Object.new].each do |x|
      assert x.equal?(receiver[0] = x)
      assert_equal :different, receiver.[]=(0, x)
    end
  end

  def test_sources_independent_of_the_argument_slot
    assert_equal [:receiver, "self"], infer("@stored = x; obj.field = self")
    assert_equal [:literal, "::Symbol"], infer("self.field = :html")
    assert_equal [:literal, "true"], infer("obj[1] = x; obj[0] = true")
    assert_nil infer("obj.field = x || self")
    assert_nil infer("obj.field = self if x")
    assert_nil infer("return x unless obj; self.field = :html")
  end

  def test_competing_origins
    assert_equal [:argument, 1], infer("raise ArgumentError unless obj.is_a?(String); obj[0] = x")
    assert_nil infer("obj && (obj[0] = x)")
    assert_nil infer("x = 1 if obj; obj[0] = x")
    ["obj.[]=(0,x)", "obj&.field = x", "x = nil; obj[0] = x",
     "obj[(x = false)] = x", "return 1 if obj; obj[0] = x",
     "obj[0] = x, 1", "obj.field = f(x)", "obj[0] ||= x"].each do |body|
      assert_nil infer(body), body
    end
  end
end
