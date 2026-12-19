require "json"
raise unless ARGV.size == 4
samples = ARGV.map do |path|
  rows = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  raw,base,witness,first,last = rows
  raise unless rows.size == 5 && last["iteration"] == 1
  evidence = witness.fetch("evidence").fetch("stored")
  raise unless evidence["type"] == "(::String | nil)" && evidence.dig("index","calls_complete") == false
  raise unless evidence.dig("index","guard","type") == "::String"
  states = [base,first,last].map do |row|
    raise unless row["diagnostics"].empty? && row["failed"].empty?
    row["calls"].map { _1.values_at("path","line","name","kind","reached") }
  end
  raise unless states.uniq.one?
  raise unless last["candidate"].match?(/def display: .* -> \(::String \| nil\)$/)
  [raw.fetch("raw"),last["candidate"],states.first]
end
before,after = samples.each_slice(2).map { |pair| raise unless pair.uniq.one?; pair.first }
raise unless before.last == after.last
raise unless before.first.include?("@label: ::String\n") && before.first.match?(/def label: .* -> ::String$/)
corrected = before.first.sub("@label: ::String\n","@label: ::String | nil\n")
  .sub(/(def label: .* -> )::String$/) { $1+"(::String | nil)" }
raise unless corrected == after.first
puts after.first.lines.grep(/label|display/)
p after.last.map { _1[3] }.tally
