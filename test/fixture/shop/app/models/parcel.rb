# frozen_string_literal: true

# What a shipping quote weighs: a value whose zone has a default.
class Parcel < Data.define(:weight, :zone)
  def initialize(weight:, zone: :domestic) = super

  def heavy? = weight > 10
end
