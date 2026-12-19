require "json"
raise unless ARGV.size == 2
rows = ARGV.map do |path|
  first,cache,last,pass = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  before = first.fetch("before")
  after = last.fetch("after")
  raise unless before["diagnostics"].empty? && after["diagnostics"].empty?
  raise unless before["failed"].empty? && after["failed"].empty?
  sites = ->(r) { r["calls"].map { _1.values_at("line","name","kind","reached") } }
  raise unless pass || sites.call(before) == sites.call(after)
  fact = cache.fetch("cache")
  raise unless fact["writes"].size == 2 && fact["storage"] == fact["values"]+["nil"]
  raise unless fact["values"] == %w[::Array[::Order] ::Customer::ActiveRecord_Relation ::LineItem::ActiveRecord_Relation]
  p [path,after["calls"].map { _1["kind"] }.tally]
  [first["raw"],last["candidate"],pass&.dig("consumer","text")]
end
raise unless rows.uniq.one?
ARGV.each do |path|
  first,cache,last,pass = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  next unless pass
  r = pass.fetch("final")
  raise unless r["diagnostics"].empty? && r["failed"].empty?
  raise unless [first["before"],last["after"],r].map { |s| s["calls"].count { _1["kind"] == "typed" } } == [11,12,13]
  changes = first["before"]["calls"].zip(r["calls"]).filter_map do |x,y|
    raise unless x.values_at("line","name") == y.values_at("line","name")
    next if x.values_at("kind","reached") == y.values_at("kind","reached")
    raise unless x["kind"] == "untyped" && y["kind"] == "typed"
    y["name"]
  end
  raise unless changes == ["map","present?"]
  raise unless r["calls"].select { _1["name"] == "present?" }.map { _1["reached"] } == [["::ActiveRecord::Core#present?"]]
end
