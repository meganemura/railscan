# frozen_string_literal: true

class Coupon < ApplicationRecord
  attribute :code, UpcaseString.new

  has_many :orders
end
