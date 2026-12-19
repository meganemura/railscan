require_relative "wb_permit_ctor"
def inspect_edge(code)
  parsed=Prism.parse(code)
  raise unless parsed.success?
  edge(parsed.value.statements.body.first,"attributes")
end
["Row.new(attributes)", "Row.create! attributes"].each { |code| raise code unless inspect_edge(code) }
["Row.new([attributes])","Row.new(attributes) { |x| x }","Row.new(attributes, &blk)",
 "Row.new(attributes, attributes)","Row.new(other.attributes)","Row.new(attributes()) { break }",
 "Row.new(*attributes)","Row.new(**attributes)","Row.new(x: attributes)","Row&.new(attributes)",
 "row.new(attributes)","Row.create(attributes)","Row.new(attributes { 1 })"].each do |code|
  raise code if inspect_edge(code)
end
puts "2 eligible forms, 13 held"
