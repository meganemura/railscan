# frozen_string_literal: true

class Coupon < ApplicationRecord
  include Labelled

  attribute :code, UpcaseString.new

  # A class-level switch a macro of Active Support defines on the class.
  thread_mattr_accessor :issuing, default: true

  # The block's methods run on the association's proxy, which extends the
  # module Active Record makes of the block.
  has_many :orders do
    def paid_total
      where(status: "paid").sum(:total)
    end
  end
end
