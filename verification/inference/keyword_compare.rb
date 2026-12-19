# frozen_string_literal: true
require "json"
mode = ARGV.shift
raise "pair" unless ARGV.size == 2
runs = ARGV.map do |path|
  data = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  arms = data.select { _1.key?("rbs") }
  steps = data.select { _1.key?("source") }.uniq
  raise "arms" unless arms.size == 3 && arms.first == arms.last && arms.map { _1["boot"] }.uniq.one?
  [arms,steps]
end
raise "different" unless runs.uniq.one?
arms,steps = runs.first
base,after = arms.take(2).map { _1.fetch("rbs") }
raise "sample" unless [base,after].all? { _1.match?(/def self.sample: .* -> ::EntryProbe$/) }
names = %w[name rank ratio]
raise "base" unless names.all? { |n| base.include?("#{n}: untyped") && base.match?(/def #{n}: .* -> untyped$/) && !base.include?("@#{n}:") }
if mode == "external"
  raise unless steps.one? && base == after && base.match?(/def self.other: \(untyped input\).* -> ::EntryProbe$/)
  puts JSON.generate(boot:arms.first.fetch("boot"),before:2,after:2,total:13)
  exit
end
if mode == "held"
  raise unless base == after && steps.empty?
else
  raise unless steps.one? && steps.first.fetch("target") == ["::EntryProbe.new"]
  rank = mode == "field" ? "::Integer | ::String" : "::Integer"
  expected = {"name"=>"::String","rank"=>rank,"ratio"=>"::Float"}
  raise unless steps.first.fetch("fields") == expected
  expected.each do |name,type|
    raise after unless after.include?("#{name}: #{type}") && after.lines.map(&:strip).include?("@#{name}: #{type}") &&
      after.lines.grep(/def #{name}:/).one? { _1.strip.split(" -> ").last.delete("()") == type }
  end
end
puts JSON.generate(boot:arms.first.fetch("boot"),before:1,after:base == after ? 1 : 10,total:11)
