# frozen_string_literal: true
require "json"
raise unless ARGV.size == 2
runs = ARGV.map do |file|
  rows = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  mri = rows.fetch(4).fetch("errors").transform_keys(&:to_i)
  raise unless mri.keys == [42,43,45,47,49,50,52,53]
  stages = rows.first(4)
  raise unless stages.map { _1["stage"] } == [0,1,2,3]
  raise unless stages.all? { _1["failed"].empty? }
  results = stages.map do |stage|
    producer,consumer = stage["diagnostics"].partition { |line,_| line < 40 }
    consumer.each { |line,msg| raise unless msg.include?("`#{mri.fetch(line)}`") }
    [producer.map(&:first),consumer.map(&:first)]
  end
  raise unless results[0] == [[],[53]] && results[1] == [[],[49,53]]
  raise unless results[2].last == mri.keys && results[3] == [[],[45,47,49,50,53]]
  p [stages.first["checker"],results]
  stages.first["checker"]
end
raise unless runs.uniq.size == 2
