# frozen_string_literal: true
require "json"
raise unless ARGV.size == 2
pairs = ARGV.map do |file|
  runs = File.readlines(file).grep(/^\{"stage"/).map { JSON.parse(_1) }
  raise unless runs.map { _1["stage"] } == [0,1,2,3]
  raise unless runs.all? { _1["failed"].empty? }
  raise unless runs.values_at(0,1,3).all? { _1["diagnostics"].empty? }
  changed = runs.last["signature"].lines - runs.first["signature"].lines
  raise unless changed.map { _1[/def (\w+)/,1] }.sort == %w[conditional identity nested overwritten]
  puts runs.map { _1["diagnostics"].size }.inspect
  runs.map { |r| [r["signature"],r["diagnostics"].map(&:first)] }
end
raise unless pairs.uniq.one?
