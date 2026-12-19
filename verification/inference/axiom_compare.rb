# frozen_string_literal: true
# Run branch_compare first for each pair. A proof here must contain the
# active signature and its conditional premises for every controller edge.
require "json"
raise "two before, two after" unless ARGV.size == 4
runs = ARGV.map { |file| File.readlines(file).grep(/^\{/).map { JSON.parse(_1) } }
raise "different boot" unless runs.flatten.map { _1.fetch("boot") }.uniq.one?
arms = runs.map { |rows| rows.select { _1["text"] } }
raise "unequal inputs" unless arms.map(&:first).uniq.one? && arms.map(&:last).uniq.one?
names = %w[streaming nonstring]
arms.each_slice(2) do |a,b|
  raise "different signatures" unless a == b
  raise "denominator" unless a.all? { _1["text"].size == 15 }
end
before,after = arms.values_at(0,2).map { _1.fetch(1).fetch("text") }
raise "unexpected changes" unless (before - after).size == names.size && names.all? do |name|
  (before-after).any? { _1.include?("def #{name}:") && _1.end_with?(" -> ::String\n") } &&
    (after-before).any? { _1.include?("def #{name}:") && _1.end_with?(" -> untyped\n") }
end
counts = runs.last(2).map do |rows|
  edges = rows.flat_map { _1.fetch("arms",[_1]) }.select { _1["coverage"] && !_1["exception"] }
  edges.each do |e|
    cover = e.fetch("coverage")
    axioms = cover.fetch("axioms")
    raise "missing witness" unless axioms.one? && axioms.first.fetch("assumed").any? && axioms.first.fetch("premises").any?
    raise "wrong signature" unless axioms.first.fetch("type") == (e["dispatch"] ? e["dispatch"].last[1] : e.fetch("declarations").last[1].fetch(0))
  end
  edges.size
end
raise unless counts.uniq.one? && counts.first.positive?
puts JSON.generate(boot:arms.first.first["boot"],withdrawn:names,observations:counts.first)
