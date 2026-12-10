# frozen_string_literal: true

class Coupon < ApplicationRecord
  include Labelled

  attribute :code, UpcaseString.new

  has_many :orders
end
