# frozen_string_literal: true

# What a printed order heads with. Only Order includes it, so a record's
# columns are there to read, its included block runs on Order, whose
# query methods take a list of values and ranges, and its class methods
# run on Order too.
module Order::Printable
  extend ActiveSupport::Concern

  included do
    scope :printable, -> { where(note: [nil, "a".."m"]) }
  end

  class_methods do
    def printable_count
      printable.count
    end
  end

  def heading = "#{status} #{note}".strip
end
