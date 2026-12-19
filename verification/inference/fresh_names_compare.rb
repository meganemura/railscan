# frozen_string_literal: true
require "json"
before,after = ARGV.map { |file| File.readlines(file).grep(/^\{"file"/).map { JSON.parse(_1) } }
raise unless !before.empty? && before.size == after.size
before.zip(after).each do |a,b|
  raise unless a.except("rows") == b.except("rows")
  rows = a["rows"]
  current = b["rows"]
  raise unless rows.size == current.size
  delta = rows.zip(current).filter_map do |old,newer|
    raise unless old.values_at("owner","name","singleton") == newer.values_at("owner","name","singleton")
    next if old["type"] == newer["type"]
    raise if old["type"]
    newer.values_at("owner","name","type")
  end
  p [File.basename(a["file"]),rows.size,rows.count { _1["type"] },delta.size,delta.take(4)]
end
