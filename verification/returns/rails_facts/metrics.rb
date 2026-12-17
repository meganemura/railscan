# frozen_string_literal: true

require "json"

def index(path)
  rows = JSON.parse(File.read("#{path}/ledger.json")).fetch("rows")
  pairs = rows.map { |r| [[r["owner"], r["kind"], r["name"], *r["site"].values_at("path","offset")],r] }
  raise "duplicate evidence" unless pairs.to_h.size == pairs.size
  pairs.to_h
end

before, after = ARGV.map { index(_1) }
raise "denominator changed" unless before.keys.sort_by(&:to_s) == after.keys.sort_by(&:to_s)
delta = after.filter_map do |key,r|
  old = before.fetch(key)
  [key,old["type"],r["type"]] if old["type"] != r["type"]
end
puts JSON.generate({before: before.values.count { _1["type"] },after: after.values.count { _1["type"] },
  size: after.size, gains: delta.count { !_1[1] }, losses: delta.count { !_1[2] },
  changes: delta.count { _1[1] && _1[2] }, causes: after.values.filter_map { _1["reason"] }.tally})
