# frozen_string_literal: true

class Coupon < ApplicationRecord
  include Labelled

  attribute :code, UpcaseString.new

  # The block's methods run on the association's proxy, which extends the
  # module Active Record makes of the block.
  has_many :orders do
    def paid_total
      where(status: "paid").sum(:total)
    end
  end
end
