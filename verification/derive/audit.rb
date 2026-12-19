# frozen_string_literal: true
require "json"

# Block-inclusive and send-only end locations can differ. Match only
# unique start+selector pairs. Retain the entire span for repeated sends.
def align(report)
  calls = report.fetch("calls")
  counts = calls.map { _1.first.values_at(0,1,3) }.tally
  indexed = calls.to_h do |key,kind,_|
    short = key.values_at(0,1,3)
    [counts.fetch(short) == 1 ? short : key,kind]
  end
  raise "ambiguous send" unless indexed.size == calls.size
  indexed
end
a,b = ARGV.map { JSON.parse(File.read(_1)) }
raise unless a.size == b.size && a.size == 3 && a.first["reader"] != b.first["reader"]
a.zip(b).each_with_index do |(left,right),i|
  [left,right].each do |r|
    raise unless r.fetch("lost").empty? && r.fetch("new_notes").empty?
    raise unless r.fetch("entries").tally == a.first.fetch("entries").tally
    target = r["calls"].select { |(path,start,_,name),_| path == "app/models/typed_id.rb" && start["line"] == 37 && name == "inspect" }
    raise unless target.one? && target.first[1] == "typed"
  end
  x,y = [left,right].map { align(_1) }
  raise "population mismatch" unless x.keys.tally == y.keys.tally && x.keys.tally == align(a.first).keys.tally
  prior = align(a.first)
  typed = x.keys.select { x[_1] == "typed" }
  raise "different typed slots" unless x.keys.all? { (x[_1] == "typed") == (y[_1] == "typed") }
  raise "lost" unless prior.all? { |key,status| status != "typed" || x[key] == "typed" }
  puts JSON.generate(stage:i,total:x.size,typed:typed.size,inspect_preserved:true,
    raw_span_delta:(left["calls"].map(&:first)-right["calls"].map(&:first)).size)
end
