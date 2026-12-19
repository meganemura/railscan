# frozen_string_literal: true
require_relative "nested_adapter"
require "minitest/autorun"
class NestedAdapterTest < Minitest::Test
  def parse_args(s)
    Prism.parse("f(#{s})").value.statements.body.first.arguments.arguments.last
  end
  def test_headers
    assert NestedAdapter.strings(parse_args('"x" => "y"'))
    assert_nil NestedAdapter.strings(parse_args('x: "y"'))
    assert_nil NestedAdapter.strings(parse_args('"x" => user'))
    assert_nil NestedAdapter.strings(parse_args('**other'))
  end
  def test_options
    assert_equal ["true"],NestedAdapter.options(parse_args("flag: true"),:p,"::String","f",[]).first
    assert_nil NestedAdapter.options(parse_args("flag: value"),:p,"::String","f",[])
  end
end
