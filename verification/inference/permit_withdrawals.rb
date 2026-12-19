# frozen_string_literal: true
require "json"

raise unless ARGV.size == 2
results = ARGV.map do |path|
  _,_,result = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  raise unless result.fetch("rejected").empty?
  names = result.fetch("sites").map { _1.fetch("method") }.sort
  rows = result.fetch("withdrawals").transform_values(&:sort)
  raise unless names.size == 12
  %w[boot Criteria.new Criteria#initialize Criteria#payload].each do |key|
    raise key unless rows.fetch(key) == names
  end
  %w[table FiltersController#filtered FiltersController#params ActionController::Parameters#permit ActionController::Parameters#[]].each do |key|
    raise key unless rows.fetch(key) == names - %w[absent right saved_empty]
  end
  raise unless rows.fetch("Criteria#again") == ["saved_empty"] && rows.fetch("Criteria#saved") == ["saved_input"]
  raise unless rows.fetch("Criteria#first") == %w[left right] && rows.fetch("Criteria#second") == %w[left right]
  raise unless rows.fetch("Criteria#value") == %w[forwarded left right wrapped]
  raise unless rows.fetch("Criteria#forward") == ["forwarded"]
  rows
end
raise unless results.uniq.one?
puts JSON.pretty_generate(results.first.transform_values(&:size))
