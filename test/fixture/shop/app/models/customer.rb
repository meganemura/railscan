# frozen_string_literal: true

class Customer < ApplicationRecord
  include Labelled

  Id = Class.new(TypedId)
  attribute :id, Id.type

  has_many :orders, -> { order(:placed_at) }, dependent: :destroy, extend: OrderListing
  has_one :last_order, -> { order(placed_at: :desc) }, class_name: "Order"
  has_many :line_items, through: :orders
  has_many :comments, as: :commentable

  normalizes :email, with: ->(email) { email.strip.downcase }
  has_secure_token :invite_token
  store :settings, accessors: [:theme], coder: JSON
end
