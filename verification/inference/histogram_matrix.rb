# frozen_string_literal: true
require "json"
# Pass the paired logs for one mode at a time. Keep the entire Shop file
# call inventory, and locate the appended methods by their source range.
raise unless ARGV.size == 2
pairs = ARGV.map do |path|
  first,*steps = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  start = first.fetch("source").lines.index { _1.match?(/^  def ranking$/) } + 1
  snapshots = [first.fetch("before")]+steps.map { _1["after"] || _1.fetch("final") }
  matrices = snapshots.map do |s|
    raise unless s["failed"].empty? && s["diagnostics"] == snapshots.first["diagnostics"]
    calls = s["calls"].map { _1.values_at("line","name","kind","reached") }
    bodies = s["results"].map { _1.values_at("line","name","body") }
    [calls,bodies]
  end
  counts = matrices.map do |calls,bodies|
    base_calls,base_bodies = matrices.first
    raise unless [calls,base_calls].map { |xs| xs.map { _1.take(2) }.tally }.uniq.one?
    raise unless [bodies,base_bodies].map { |xs| xs.map { _1.take(2) }.tally }.uniq.one?
    raise unless base_calls.select { _1[2] == "typed" }.tally.all? { |row,n| calls.count(row) >= n }
    raise unless base_bodies.reject { _1.last.include?("untyped") }.tally.all? { |row,n| bodies.count(row) >= n }
    subset = bodies.select { _1.first >= start }
    [subset.count { !_1.last.include?("untyped") },subset.size,calls.count { _1[2]=="typed" },calls.size]
  end
  p [counts,snapshots.first["diagnostics"].size]
  [first["source"],first["boot"],matrices.map(&:last)]
end
raise unless pairs.uniq.one?
