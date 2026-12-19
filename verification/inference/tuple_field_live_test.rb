# frozen_string_literal: true
require "json"
raise unless ARGV.size == 2
runs = ARGV.map do |file|
  rows = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  raise unless rows.map { _1["stage"] } == %w[base readers fields consumers joint]
  raise unless rows.map { |r| r["errors"].map(&:first) } == [[13,14,15],[11,12,13,14,15],[15],[13,14,15],[15]]
  raise unless rows.last["errors"].first.last.include?("`abs`")
  results = rows.map do |row|
    methods = row["types"].grep(/def /)
    raise unless methods.size == 6 && row["types"].size == 8
    methods.count { !_1.end_with?(" -> untyped\n") }
  end
  raise unless results == [2,2,2,4,4]
  p [rows.first["checker"],results]
  rows.first["checker"]
end
raise unless runs.uniq.size == 2
