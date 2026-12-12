# frozen_string_literal: true

# A library outside the app's code with no signature, as a gem without one
# would be: the app mixes it in, and railscan writes its shape.
module Tracking
  def tracking_number(prefix = "SHP") = "#{prefix}-#{object_id}"
end
