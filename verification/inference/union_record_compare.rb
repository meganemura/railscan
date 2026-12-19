require "json"
raise unless ARGV.size == 2
answers = ARGV.map do |file|
  a,partial,fresh,union,final = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  reports = [a["before"],partial["after"],fresh["closed"],union["typed"],final["final"]]
  raise unless reports.all? { _1["diagnostics"].empty? && _1["failed"].empty? && _1["calls"].size == 15 }
  raise unless reports.map { |r| r["calls"].count { _1["kind"] == "typed" } } == [9,9,9,15,15]
  delta = reports.first["calls"].zip(reports.last["calls"]).filter_map do |x,y|
    raise unless x.values_at("line","name") == y.values_at("line","name")
    next if x.values_at("kind","reached") == y.values_at("kind","reached")
    raise unless x["name"] == "[]" && x["kind"] == "untyped" && y["kind"] == "typed"
    x["line"]
  end
  raise unless delta == [11,14,17,20,23,24]
  raise unless final["text"].include?("-> ::Payload[nil]") && union["union"]["observations"].size == 3
  raise unless reports.last["bodies"].last(2).map { _1["body"] } == %w[::String ::Integer]
  p [file,delta]
  final["text"]
end
raise unless answers.uniq.one?
