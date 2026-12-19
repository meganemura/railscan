# frozen_string_literal: true
require "json"
%w[scarp steep].each do |checker|
  base,after = %w[before after].map { JSON.parse(File.read("#{ARGV.first}/#{checker}-#{_1}.json")) }
  raise unless base["paths"] == after["paths"]
  raise unless base["calls"].map(&:first).tally == after["calls"].map(&:first).tally
  typed = [base,after].map { |report| report["calls"].select { _1[1] == "typed" && _1.last != "untyped" } }
  if ARGV[1] == "partial"
    raise unless typed.last.size == typed.first.size + 4 && (typed.first - typed.last).empty?
    raise unless after["notes"] == base["notes"]
  end
  p [checker,base["calls"].size,typed.map(&:size),(typed.first-typed.last).size]
  p after["calls"].select { _1.first.last == "pick" }.map(&:last)
  p after["notes"] - base["notes"]
  p base["notes"] - after["notes"]
end
