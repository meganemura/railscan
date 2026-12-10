# frozen_string_literal: true

class LineItem < ApplicationRecord
  attribute :order_id, Order::Id.type
  attribute :unit_price, Money::Type.new

  belongs_to :order

  # An item answers what its order answers, such as summary.
  delegate_missing_to :order
end
