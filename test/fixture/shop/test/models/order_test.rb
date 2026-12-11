# frozen_string_literal: true

require "test_helper"

class OrderTest < ActiveSupport::TestCase
  setup do
    regular("aki")
  end

  test "a placed order is among its customer's placed orders" do
    customer = Customer.find_by!(email: "aki@example.com")
    assert_equal 1, Order.placed.where(customer_id: customer.id).count
  end

  test "an order with no items has no skus" do
    assert_empty Order.where(status: "pending").first!.line_items.pluck(:sku)
  end
end
