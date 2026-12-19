# frozen_string_literal: true
require "json"
dir = ARGV.fetch(0)
matrix = JSON.parse(File.read("#{dir}/slots.json"))
rows = matrix.fetch("records")
raise unless rows.size == 136 && rows.map { _1["position"] }.uniq.size == 136
rows.each do |row|
  before,peer,after = row.fetch("values")
  raise if after["grade"] == "unknown"
  [before,peer].each { |r| raise row.inspect unless r["grade"] == "unknown" || r["type"] == after["type"] }
end
%w[scarp steep].each do |name|
  runs = JSON.parse(File.read("#{dir}/#{name}.json"))
  raise unless runs.size == 3
  counts = runs.map do |run|
    calls = run.fetch("calls")
    raise unless calls.size == 314 && calls.map(&:first).tally == runs.first["calls"].map(&:first).tally
    raise unless run["lost"].empty? && run["new_notes"].empty?
    match = calls.select { |pos,_,_| pos.first == "app/models/typed_id.rb" && pos[1]["line"] == 37 && pos.last == "inspect" }
    raise unless match.one? && match.first.drop(1) == ["typed",["::Kernel#inspect"]]
    values = calls.zip(run.fetch("expressions")).filter_map { |c,t| c.first if t.first == "specified" }
    p [name,calls.count { _1[1] == "typed" },values.size,run["entries"].size]
    values.tally
  end
  raise unless runs.last["calls"].all? { _1[1] == "typed" } && runs.last["entries"].empty?
  counts.take(2).each { |s| raise unless s.all? { |k,n| counts.last.fetch(k,0) >= n } }
end
