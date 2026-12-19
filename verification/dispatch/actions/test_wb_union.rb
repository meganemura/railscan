require_relative "wb_union"

[
  ["::String?", "::String | nil", "same_union"],
  ["true | ::String", "::String | true", "same_union"],
  ["::Array[String?]", "::Array[String]?", "review"],
  ["bool?", "true | nil", "review"],
  ["::String", "::String?", "nil_delta"],
  ["::A", "A", "review"],
  ["::Array[", "::Array", "unparsed"]
].each do |a,b,expected|
  raise a unless WBUnion.compare(a,b)==expected && WBUnion.compare(b,a)==expected
end
