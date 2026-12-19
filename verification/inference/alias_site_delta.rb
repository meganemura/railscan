# frozen_string_literal: true
require "json"

left,right = ARGV.map do |path|
  JSON.parse(File.foreach(path).find { _1.start_with?('{"file"') })
end
raise unless left.except("rows") == right.except("rows")
old,newer = [left,right].map do |log|
  rows = log.fetch("rows")
  index = rows.to_h { |r| [r.values_at("owner","name","singleton"),r] }
  raise unless index.size == rows.size
  index
end
raise unless old.keys.sort_by(&:inspect) == newer.keys.sort_by(&:inspect)
gains = newer.select do |key,row|
  before = old.fetch(key)["type"]
  raise key.inspect if before && row["type"] != before
  row["type"] && !before
end
p [old.size,old.values.count { _1["type"] },gains.size,gains.values.count { !_1["type"].include?("untyped") }]
gains.each do |key,row|
  reason = old.fetch(key)["reason"].to_s
  selector = reason[/may replace .*?#(\S+) at /,1]
  raise reason if selector&.start_with?("on_")
  puts JSON.generate(key:,type:row["type"],reason:,selector:,digest:left["digest"])
end
