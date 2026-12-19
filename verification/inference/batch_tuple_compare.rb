# frozen_string_literal: true
require "json"
raise unless ARGV.size == 2
runs = ARGV.map do |path|
  a,b,c,d,e = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  phases = [a["before"],b["after"],c["second"],e["projected"]]
  raise unless phases.all? { _1["failed"].empty? && _1["diagnostics"] == phases.first["diagnostics"] }
  rejected = d["refined"]["diagnostics"] - phases.first["diagnostics"]
  raise unless rejected.one? && rejected.first.first == 55
  raise unless e["components"].values.map { _1["result"] } == ["::Integer?","::String?"]
  raise unless c["next_rbs"].lines.grep(/self.third_pair:/) == e["derived"].lines.grep(/self.third_pair:/)
  calls = phases.map { |s| s["calls"].map { _1.values_at("line","name","kind","reached") }.sort }
  types = phases.map { |s| s["results"].select { _1["line"] >= 26 }.map { _1.values_at("line","name","body") }.sort }
  p [types.map { |ts| ts.count { !_1.last.include?("untyped") } },types.last.size,calls.map { |x| x.count { _1[2]=="typed" } },calls.first.size]
  raise unless calls.last-calls[2] == [[60,"succ","typed",["::Integer#succ"]],[61,"length","typed",["::String#length"]]]
  raise unless calls[2]-calls.last == [[60,"succ","untyped",[]],[61,"length","untyped",[]]]
  raise unless types.last-types[2] == [[60,"next_number","(::Integer | nil)"],[61,"code_length","(::Integer | nil)"]] && types.last.size == 13
  p [types.last-types[2],calls.last-calls[2]]
  [a["source"],a["boot"],e["derived"],types,calls]
end
raise unless runs.uniq.one?
