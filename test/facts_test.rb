# frozen_string_literal: true

require "test_helper"

# Facts are parsed once, at the boundary, and a fact railscan cannot use is
# refused with the place it sits.
class FactsTest < Minitest::Test
  def committed = JSON.parse(File.read(File.join(Shop::DIR, Railscan::Workspace::FACTS)))

  def refusal(&change)
    json = committed
    change.call(json)
    error = assert_raises(Railscan::Facts::Invalid) { Railscan::Facts.parse(JSON.generate(json)) }
    error.message
  end

  def test_the_committed_facts_round_trip_through_json
    assert_equal Shop.facts, Railscan::Facts.parse(Shop.facts.to_json)
    assert_equal File.read(File.join(Shop::DIR, Railscan::Workspace::FACTS)), Shop.facts.to_json
  end

  def test_the_shop_reads_as_its_models_say
    order = Shop.facts.model("Order")
    assert_equal %w[Comment Coupon Customer GiftCoupon LineItem Order], Shop.facts.models.map(&:name)
    assert_equal [["id", "::Order::Id", "::Order::Id | ::Integer | ::String"],
                  ["status", %("pending" | "paid" | "shipped"), %("pending" | "paid" | "shipped" | :pending | :paid | :shipped)],
                  ["placed_at", "::ActiveSupport::TimeWithZone", "::ActiveSupport::TimeWithZone | ::Time"]],
                 order.attributes.values_at(0, 3, 5).map { [_1.name, _1.reads, _1.writes] }
    assert_equal [false, true], order.attributes.values_at(0, 5).map(&:null)
    assert_equal ["placed"], order.scopes
    assert_equal [%w[customer belongs_to Customer], %w[coupon belongs_to Coupon], %w[line_items has_many LineItem]],
                 order.associations.map { [_1.name, _1.macro, _1.model] }
    assert_equal "Coupon", Shop.facts.model("GiftCoupon")&.superclass
    assert_equal [["ApplicationRecord", "ActiveRecord::Base"]], Shop.facts.abstract_classes.map { [_1.name, _1.superclass] }
  end

  def test_what_stays_untyped_says_why
    entries = Shop.facts.models.flat_map { |model| model.untyped.map { "#{model.name} #{_1.subject}: #{_1.reason}" } }
    assert_equal [
      "Comment association commentable: a polymorphic association can hold a record of any model",
      "Coupon attribute code: UpcaseString is a type railscan does not know",
      "Customer attribute preferences: a JSON column has no declared shape",
      "Customer attribute settings: a serialized column holds whatever its coder loads",
      "Customer store accessor theme: the store settings declares no type for its keys",
      "GiftCoupon attribute code: UpcaseString is a type railscan does not know"
    ], entries
  end

  def test_a_fact_railscan_cannot_use_is_refused_with_its_place
    assert_equal "facts.railscan: format 2, but this railscan reads format 1", refusal { _1["railscan"] = 2 }
    assert_equal "facts.models[0].associations[0].macro: missing", refusal { _1["models"][0]["associations"][0].delete("macro") }
    assert_equal "facts.models[0].name: expected string, got 3", refusal { _1["models"][0]["name"] = 3 }
    assert_match(/\Afacts\.models\[1\]\.attributes\[0\]\.reads: "::Money \|" is not an RBS type/,
                 refusal { _1["models"][1]["attributes"][0]["reads"] = "::Money |" })
    assert_match(/\Afacts: not JSON/, assert_raises(Railscan::Facts::Invalid) { Railscan::Facts.parse("{") }.message)
  end
end
