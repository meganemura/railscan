require "json"
raise unless ARGV.size == 2
projected = ARGV.map do |f|
  rows = File.readlines(f).grep(/^\{/).map { JSON.parse(_1) }
  before,after,revert = rows.select { _1["calls"] }
  raise unless before["calls"] == revert["calls"] && before["diagnostics"] == revert["diagnostics"]
  raise unless rows.first["raw"] == revert["text"]
  raise unless [after,revert].all? { _1["failed"].empty? }
  ids = ->(row) { row["calls"].map { _1.values_at("path","line","name") } }
  raise unless ids.call(before) == ids.call(after)
  diff = before["calls"].zip(after["calls"]).reject { |a,b| a == b }
  puts JSON.generate(path:f,delta:diff.map { |a,b| [a["name"],a["kind"],b["kind"],b["reached"]] },
    diagnostics:after["diagnostics"],counts:[before,after].map { _1["calls"].map { |c| c["kind"] }.tally })
  raise unless after["diagnostics"] == before["diagnostics"] && diff.all? { |a,b| a["kind"] != "typed" || a["reached"] == b["reached"] }
  after["text"]
end
raise unless projected.uniq.one?
