# frozen_string_literal: true
require_relative "forwarded_keys"
require "minitest/autorun"

class ForwardedKeysTest < Minitest::Test
  def check(s,keys=[])
    tree = Prism.parse("def helper(**options); #{s}; target(**options); end")
    assert tree.success?
    ForwardedKeys.absences(tree.value.statements.body.first,keys)
  end
  def test_delete
    assert_equal "nil",check("options.delete(:data)",["title"]).first.last
    assert_nil check("options.delete(:data)",["data"])
    assert_nil check("options.delete(:data) { true }")
    assert_nil check("options[:data] = true; options.delete(:data)")
    assert_nil check("options.delete(key)")
    assert_nil check("other(options)")
  end
end
