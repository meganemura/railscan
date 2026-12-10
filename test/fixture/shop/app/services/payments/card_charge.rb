# frozen_string_literal: true

# Charges a card for an order. Payments is a namespace that is only a
# directory.
class Payments::CardCharge
  def initialize(order) = @order = order

  def amount = @order.total
end
