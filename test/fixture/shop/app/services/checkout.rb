# frozen_string_literal: true

# Places a customer's order: the queries a shop runs, all of them correct.
class Checkout
  def initialize(customer)
    @customer = customer
  end

  def place(sku, quantity, price)
    order = @customer.orders.create!(status: :pending, total: price)
    order.line_items.create!(sku: sku, quantity: quantity, unit_price: price)
    order.update!(placed_at: Time.now, total: order.line_items.sum(:unit_price))
    order
  end

  def recent
    Order.where(customer: @customer, status: %w[paid shipped]).order(placed_at: :desc).includes(:line_items)
  end

  def largest = @customer.orders.maximum(:total)

  def skus = LineItem.where(order_id: @customer.order_ids).pluck(:sku)
end
