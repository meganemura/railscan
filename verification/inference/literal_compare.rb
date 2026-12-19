# frozen_string_literal: true
require "json"
raise unless ARGV.size == 6
pairs = ARGV.each_slice(3).map do |files|
  runs = files.map { |f| File.readlines(f).grep(/^\{/).map { JSON.parse(_1) } }
  raise unless runs.map { _1.take(2) }.uniq.one?
  base = runs.first.first["before"]
  stages = runs.map { _1.last["after"] }
  raise unless stages.all? { _1["failed"].empty? && _1["diagnostics"] == base["diagnostics"] }
  bodies = stages.map { |s| s["results"].map { _1.values_at("line","name","body") } }
  calls = stages.map { |s| s["calls"].map { _1.values_at("line","name","kind","reached") } }
  raise unless bodies[0]-bodies[1] == [[222,"maybe_written","(::String | false)"],[223,"missing_write","(nil | false)"]]
  raise unless bodies[1]-bodies[0] == [[222,"maybe_written","::String"],[223,"missing_write","false"]]
  raise unless bodies[1]-bodies[2] == [[224,"stored_length","untyped"]] && bodies[2]-bodies[1] == [[224,"stored_length","::Integer"]]
  raise unless calls[0] == calls[1] && calls[1]-calls[2] == [[224,"length","untyped",[]]] &&
    calls[2]-calls[1] == [[224,"length","typed",["::String#length"]]]
  runs.drop(1).each { raise unless _1.last.dig("proof","read_conditional","split") == {"::String"=>"::String","nil"=>"false"} }
  p calls.map { |trace| [trace.count { _1[2] == "typed" },trace.size] }
  [bodies,calls,runs.map { _1.last["candidate"] }]
end
raise unless pairs.uniq.one?
