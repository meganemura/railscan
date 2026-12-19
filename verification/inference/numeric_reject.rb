require "json"
ARGV.each do |f|
  rows = File.readlines(f).grep(/^\{/).map { JSON.parse(_1) }
  before,after,revert = rows.select { _1["calls"] }
  raise unless before["calls"] == revert["calls"] && before["diagnostics"] == revert["diagnostics"]
  raise unless rows.first["raw"] == revert["text"]
  raise unless [after,revert].all? { _1["failed"].empty? }
  added = after.fetch("diagnostics") - before.fetch("diagnostics")
  p [f,added,after["calls"].map { _1["kind"] }.tally]
  raise if added.empty?
end
