# frozen_string_literal: true
require_relative "form_yield_domain"
require "minitest/autorun"

class FormYieldDomainTest < Minitest::Test
  def test_nullable_entry
    src = 'def wrap(item, &); form_with model: item, url: link(item.parent), &; end'
    gate = lambda do |s|
      tree = Prism.parse(s)
      assert tree.success?
      FormYieldDomain.gate(tree.value.statements.body.first)
    end
    assert_equal ["item","parent"],gate.call(src).take(2)
    assert_nil gate.call(src.sub("item.parent","item&.parent"))
    assert_nil gate.call(src.sub("item.parent","other.parent"))
    assert_nil gate.call(src.sub("model: item","model: other"))
    assert_nil gate.call(src.sub("item.parent","item.parent || default"))
  end
end
