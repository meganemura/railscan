# frozen_string_literal: true
require "json"
raise unless ARGV.size == 2
runs = ARGV.map do |file|
  a,b,c,d,e,f = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  phases = [a["before"],b["after"],c["second"],e["third"]]
  raise unless phases.all? { _1.fetch("failed").empty? }
  raise unless phases.map { _1.fetch("diagnostics") }.uniq.one?
  proof = d.fetch("cache")
  raise unless proof["verified"] == false && proof.dig("producer","boot") == a["boot"]
  raise unless d["original"].include?("@items: ::Hash[untyped, untyped]")
  bodies = phases.map { |s| s["results"].map { _1.values_at("line","name","body") }.sort }
  calls = phases.map { |s| s["calls"].map { _1.values_at("line","name","kind","reached") }.sort }
  offset = a.fetch("source").lines.index { _1.strip == "class OrderCache" } + 1 - 57
  raise unless calls[2]-calls[3] == [[71+offset,"fetch","untyped",[]]] && calls[3]-calls[2] == [[71+offset,"fetch","typed",[]]]
  raise unless (bodies[2]-bodies[3]).map(&:first) == [66+offset,70+offset]
  raise unless bodies.last.select { [66+offset,70+offset].include?(_1.first) }.map(&:last) == ["({ :amount => ::Integer, :code => ::String } | nil)","(::String | nil)"]
  if f
    last = f.fetch("fourth")
    raise unless last["failed"].empty? && last["diagnostics"] == phases.first["diagnostics"]
    bodies << last["results"].map { _1.values_at("line","name","body") }.sort
    calls << last["calls"].map { _1.values_at("line","name","kind","reached") }.sort
    raise unless calls[3]-calls[4] == [[74+offset,"fetch","untyped",[]]] && calls[4]-calls[3] == [[74+offset,"fetch","typed",[]]]
    raise unless bodies[3][0...-1] == bodies[4][0...-1] && bodies.last.last.last == "(::Integer | nil)"
  end
  p [bodies.map { |xs| xs.count { |line,_,t| line >= 26 && !t.include?("untyped") } },calls.map { |xs| xs.count { _1[2] == "typed" } },calls.first.size]
  [a["source"],a["boot"],proof,bodies,calls]
end
raise unless runs.uniq.one?
