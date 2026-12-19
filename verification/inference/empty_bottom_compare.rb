require "json"
raise unless ARGV.size == 2
results = ARGV.map do |path|
  rows = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  before = rows.first.fetch("before")
  projection = rows.find { _1.key?("candidate") }
  after = projection.fetch("after")
  raise unless before["diagnostics"].empty? && after["diagnostics"].empty? && after["failed"].empty?
  raise unless before["calls"].size == after["calls"].size
  changes = before["calls"].zip(after["calls"]).filter_map do |x,y|
    raise unless x.values_at("line","name") == y.values_at("line","name")
    next if x.values_at("kind","reached") == y.values_at("kind","reached")
    raise unless x["kind"] == "untyped" && y["kind"] == "typed" && y["reached"].sort == %w[::Array#map ::Enumerable#map]
    y["name"]
  end
  raise unless changes == ["map"]
  candidate = projection["candidate"]
  raise unless candidate.lines.grep(/^  def rows:/).one? { _1.scan("::Enumerable[bot]").size == 2 }
  if (forward = rows.find { _1.key?("edge") })
    raise unless forward["partial"]["failed"].empty? && forward["partial"]["diagnostics"].empty?
    raise unless forward["actual"].scan("::Enumerable[bot]").size == 2
    raise unless candidate.include?("private def collect_flags: (#{forward["actual"]} records)")
    raise unless candidate.scan("::Enumerable[bot]").size == 4
  else
    raise unless candidate.scan("::Enumerable[bot]").size == 2
  end
  if (consumer = rows.find { _1.key?("consumer") })
    raise unless consumer["consumer"]["members"] == ["::Order"]
    raise unless consumer["final"]["diagnostics"].empty? && consumer["final"]["failed"].empty?
  else
    raise unless rows.any? { _1["mapped"] }
  end
  p [path,after["calls"].map { _1["kind"] }.tally]
  [projection["candidate"],consumer&.dig("consumer","text")]
end
raise unless results.uniq.one?
