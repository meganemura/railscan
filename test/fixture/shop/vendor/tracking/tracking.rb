# frozen_string_literal: true

# A library outside the app's code with no signature, as a gem without one
# would be: the app mixes it in and calls its classes, and railscan writes
# their shape.
module Tracking
  def tracking_number(prefix = "SHP") = "#{prefix}-#{object_id}"

  # A carrier's own page for a tracking number.
  class Page
    def self.url_for(number) = "https://track.example/#{number}"
  end
end
