# frozen_string_literal: true
require "json"
require "rbs"

runs = ARGV.map { |path| File.readlines(path).grep(/^\{/).map { JSON.parse(_1) } }
raise unless runs.size == 2
runs.each do |proof,base,model,client|
  raise unless proof.fetch("proofs").size == (ENV["CONSTRUCT"] ? 4 : 3)
  stages = [base,model,client]
  raise unless stages.map { _1.fetch("stage") } == %w[base model client]
  raise unless stages.all? { _1.fetch("diagnostics").empty? && _1.fetch("failed").empty? }
  calls = stages.map { _1.fetch("calls").map { |c| c.values_at("path","line","name","kind") }.sort }
  raise unless calls.map { _1.map { |t| t.take(3) } }.uniq.one?
  raise unless (calls.first.select { _1.last == "typed" } - calls.last).empty?
  slots = stages.map do |row|
    row.fetch("text").to_h do |line|
      RBS::Parser.parse_signature("class Check\n#{line}end\n")
      name,ret = line.scan(/def self\.(\w+): .* -> (.*)$/).fetch(0)
      [name,ret]
    end
  end
  raise unless slots.map(&:keys).uniq.one? && slots.first.size == (ENV["CONSTRUCT"] ? 7 : 5)
  raise unless slots.first.values.all? { _1.include?("untyped") }
  raise unless slots.last.fetch("ranked") == "::Array[::Topic]"
  %w[insert_missing issue].each { raise unless slots.last.fetch(_1) == "::Array[::Alert]" }
  %w[top first_id].each { raise unless slots.last.fetch(_1).include?("nil") }
  if ENV["CONSTRUCT"]
    raise unless slots.last.fetch("assemble") == "::Array[::Alert]" && slots.last.fetch("preview") == "(::Alert | nil)"
    raise unless base.fetch("bodies").fetch("prepare") == "self"
  end
  puts JSON.generate(before:slots.first,after:slots.last,calls:calls.map { _1.map(&:last).tally })
end
raise unless runs.map { _1.map { |row| row.slice("proofs","text","diagnostics") } }.uniq.one?
