# frozen_string_literal: true

# The label on a parcel, numbered by a library with no signature.
class ParcelLabel
  include Tracking

  def text = tracking_number("PCL")
end
