# frozen_string_literal: true
require "json"
changes = ARGV.each_slice(2).map do |pair|
  base,after = pair.map do |f|
    rows = JSON.parse(File.read(f))
    index = rows.to_h { |r| [r.values_at("owner","name","singleton"),r] }
    raise unless index.size == rows.size
    index
  end
  raise unless base.keys.sort_by(&:inspect) == after.keys.sort_by(&:inspect)
  delta = {}
  base.each do |key,old|
    value = after.fetch(key)["type"]
    next if old["type"] == value
    raise key.inspect if old["type"]
    delta[key] = value
  end
  p [base.size,delta.size,delta.keys.count { base[_1]["reason"].to_s.include?("may replace") }]
  solid = ->(v) { v && !v.include?("untyped") }
  p [base.values.count { solid.call(_1["type"]) },after.values.count { solid.call(_1["type"]) },delta.values.tally]
  delta
end
shared = changes.reduce { |a,b| a.select { |k,v| b[k] == v } }
p [shared.size,shared.first(5)]
