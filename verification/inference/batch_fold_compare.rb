# frozen_string_literal: true
require "json"
raise unless ARGV.size == 2
pairs = ARGV.map do |file|
  a,b,c = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  snapshots = [a.fetch("before"),b.fetch("after"),c.fetch("second")]
  raise unless snapshots.all? { _1.fetch("failed").empty? }
  raise unless snapshots.map { _1.fetch("diagnostics") }.uniq.one?
  raise unless [b["proof"],c["lookups"]].all? { |h| h.size == 3 && h.values.all? { _1["boot"] == a["boot"] && !_1["verified"] } }
  bodies = snapshots.map { |s| s["results"].map { _1.values_at("line","name","body") }.sort }
  calls = snapshots.map { |s| s["calls"].map { _1.values_at("line","name","kind","reached") }.sort }
  raise unless calls[0] == calls[1] && calls[1]-calls[2] == [[53,"fetch","untyped",[]],[54,"fetch","untyped",[]],[55,"values_at","untyped",[]]]
  raise unless calls[2]-calls[1] == [[53,"fetch","typed",[]],[54,"fetch","typed",[]],[55,"values_at","typed",["::Hash#values_at"]]]
  slots = bodies.map { _1.select { |line,_,_| line >= 26 } }
  raise unless slots.all? { _1.size == 9 }
  typed = slots.map { |xs| xs.reject { _1.last.include?("untyped") } }
  raise unless typed.map(&:size) == [0,5,8] && (typed[1]-typed[2]).empty?
  raise unless slots.last.last(3).map(&:last) == ["(::String | nil)","(::Integer | nil)","(::Array[(::Integer | ::String | nil)] | nil)"]
  raise unless bodies.map { _1.reject { |line,_,_| line >= 26 } }.uniq.one?
  p [typed.map(&:size),calls.map { |xs| xs.count { _1[2] == "typed" } },calls.first.size]
  [a["source"],a["boot"],a["raw"],b["candidate"],c["next_rbs"],bodies,calls]
end
raise unless pairs.uniq.one?
