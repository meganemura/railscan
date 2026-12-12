# frozen_string_literal: true

# What a printed order heads with. Only Order includes it, so a record's
# columns are there to read.
module Order::Printable
  extend ActiveSupport::Concern

  def heading = "#{status} #{note}".strip
end
