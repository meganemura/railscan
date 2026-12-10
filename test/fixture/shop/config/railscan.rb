# frozen_string_literal: true

# The Ruby types of the attribute types this app defines.
Railscan.attribute_type "TypedId::Type" do |type|
  { reads: type.id_class, writes: [type.id_class, Integer, String] }
end
Railscan.attribute_type "Money::Type", reads: Money, writes: [Money, Integer]
