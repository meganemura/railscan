# frozen_string_literal: true
require "json"

runs = ARGV.map { |file| File.readlines(file).grep(/^\{/).map { JSON.parse(_1) } }
runs.flatten.each { _1["diagnostics"]&.sort! }
raise unless runs.size == 2 && runs.first == runs.last && runs.first.size == 3
proofs,base,after = runs.first
raise unless base.fetch("diagnostics").empty?
raise unless base.fetch("rbs").scan(/ -> untyped$/).size == 8
if ENV["EFFECT"]
  raise unless proofs.fetch("effect").fetch("result") == %w[nil Value0]
  raise unless after.fetch("diagnostics").map(&:first).sort == [24,25]
  puts "Rejected the tuple-changing private RBS. Keep the separate mutation witness."
  exit
end
if !ENV["TUPLE"]
  raise unless after.fetch("diagnostics").map(&:first).sort == [8,11,14]
  puts "Rejected homogeneous array widening."
  exit
end
raise unless after.fetch("diagnostics").empty?
raise unless after.fetch("bodies").values_at("latest_number","latest_name","head") == %w[::Integer ::String nil]
if ENV["GENERIC"]
  raise unless proofs.fetch("boundary").fetch("result") == %w[nil Value0]
  raise unless after.fetch("bodies").fetch("boundary") == "[nil, Value0]"
  raise unless after.fetch("rbs").scan(/def \w+: \[Value0\] .* -> \[nil, Value0\]$/).size == 2
end
raise unless after.fetch("rbs").include?("def insert: (list: untyped, item: untyped)")
puts JSON.generate(returns:8-after.fetch("rbs").scan(/ -> untyped$/).size,inputs:ENV["GENERIC"] ? 2 : 0)
