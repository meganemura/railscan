require "json"
raise unless ARGV.size == 2
texts = ARGV.map do |path|
  first,second,third = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  final = third.fetch("final")
  raise unless final["evidence"].map { _1["method"] }.sort == %w[number order_value page_value text]
  states = [first["before"],second["after"],third["closed"]]
  raise unless states.all? { _1["diagnostics"].empty? && _1["failed"].empty? && _1["calls"].size == 9 }
  raise unless states.map { |s| s["calls"].count { _1["kind"] == "typed" } } == [5,9,9]
  changes = states.first["calls"].zip(states.last["calls"]).filter_map do |x,y|
    raise unless x.values_at("line","name") == y.values_at("line","name")
    next if x.values_at("kind","reached") == y.values_at("kind","reached")
    raise unless x["name"] == "[]" && x["kind"] == "untyped" && y["kind"] == "typed"
    x["line"]
  end
  raise unless changes.size == 4
  p [path,changes]
  final["text"]
end
raise unless texts.uniq.one?
