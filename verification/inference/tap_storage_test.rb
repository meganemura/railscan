# frozen_string_literal: true
require_relative "tap_storage"
require "minitest/autorun"
class TapStorageTest < Minitest::Test
  def route(body)
    tree = Prism.parse("def build; #{body}; end").value
    write = tree.breadth_first_search { |x| Prism::CallNode === x && x.name==:v= }
    TapStorage.producer(tree.statements.body.first,write)
  end
  def test_local
    assert route("v=produce; create!.tap { it.v=v }")
    assert_nil route("v=produce; create!.tap { it.v=other }")
    assert_nil route("v=produce; v=external; create!.tap { it.v=v }")
    assert_nil route("v=produce; create!(v=external).tap { it.v=v }")
    assert_nil route("v=produce; create!.tap { it.v=v; other }")
  end
end
