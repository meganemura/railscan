# frozen_string_literal: true

# The size of a parcel: a Struct, built with positions or with keywords,
# with a method of its own written in the block Struct.new runs on it.
Dimensions = Struct.new(:width, :height) do
  def sides
    [width, height]
  end
end
