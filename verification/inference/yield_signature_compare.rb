# frozen_string_literal: true
require "json"

def slots(lines)
  cells = {}
  lines.each do |line|
    match = line.match(/def (\w+): /)
    unless match
      key, type = line.strip.split(": ")
      raise "field" unless %w[@saved @key].include?(key)
      cells[key] = type
      next
    end
    name = match[1]
    cells[name] = line.split(" -> ").last.strip
    if %w[fallthrough with_key].include?(name)
      cells["#{name}.key"] = line.match(/\(([^()]+) key\)/)[1]
    end
  end
  raise "denominator" unless cells.keys.grep(/\A\w+\z/).size == 15 && cells.keys.grep(/\.key$/).size == 2
  cells.reject { |_,value| value.include?("untyped") }
end

raise "two logs" unless ARGV.size == 2
runs = ARGV.map do |path|
  lines = File.readlines(path)
  arms = lines.grep(/^\{"boot".*"text":/).map { JSON.parse(_1) }
  raise "boot" unless arms.size == 3 && arms.map { _1["boot"] }.uniq.one? && arms.first == arms.last
  samples = lines.grep(/^relation /).map { JSON.parse(_1.delete_prefix("relation ")) }
  raise "diagnostics" unless samples.size == 3 && samples.all? { _1.fetch("diagnostics").empty? }
  base, generic, combined = samples.map { slots(_1.fetch("rbs")) }
  direct = slots(arms[1].fetch("text"))
  relation = {"visit"=>"Result","with_key"=>"Result","fallthrough"=>"(Result | nil)"}
  raise "before" unless base == slots(arms[0].fetch("text"))
  count = ENV["BREAK_EDGE"] == "1" ? 10 : 9
  raise "break" if count == 10 && direct["other"] != "false"
  raise "projection" unless direct["held"] == "(::String | nil)" && direct.size == base.size + count
  raise "generic" unless generic == base.merge(relation) && combined == direct.merge(relation)
  raise "private" if combined.key?("@key") && combined["with_key.key"] != "::String | nil"
  [arms.first.fetch("boot"),samples,[base,generic,direct,combined].map(&:size)]
end
raise "disagreement" unless runs.uniq.one?
puts JSON.generate(boot:runs.first[0],counts:runs.first.last,total:19)
