# frozen_string_literal: true
require "json"
dir = ARGV.fetch(0)
matrix = JSON.parse(File.read("#{dir}/slots.json"))
rows = matrix.fetch("records")
raise unless rows.size == 136 && rows.map { _1["position"] }.uniq.size == rows.size
columns = rows.map { _1["values"] }.transpose
raise unless columns.map { |col| col.count { !%w[void unknown].include?(_1["grade"]) } } == [125,116,127]
rows.each do |row|
  before,peer,after = row.fetch("values")
  [before,peer].each { |r| raise row.inspect unless r["grade"] == "unknown" || r["type"] == after["type"] }
  raise if after["grade"] == "void" && (after["key"].last != "initialize" || !row["position"].last.nil?)
end
p columns.last.map { _1["grade"] }.tally
%w[scarp steep].each do |name|
  runs = JSON.parse(File.read("#{dir}/#{name}.json"))
  raise unless runs.size == 4
  runs.each do |r|
    raise unless r["calls"].size == 314 && r["entries"] == runs.first["entries"]
    raise unless r["lost"].empty? && r["new_notes"].empty?
    match = r["calls"].select { |pos,_,_| pos.first == "app/models/typed_id.rb" && pos[1]["line"] == 37 && pos.last == "inspect" }
    raise unless match.one? && match.first.drop(1) == ["typed",["::Kernel#inspect"]]
  end
  sets = runs.map { |r| r["calls"].select { _1[1] == "typed" }.map(&:first).tally }
  sets.take(3).each { |s| raise unless s.all? { |k,n| sets.last.fetch(k,0) >= n } }
  p [name,sets.map { _1.values.sum },"inspect retained"]
end
