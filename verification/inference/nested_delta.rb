# frozen_string_literal: true
require File.expand_path("verification/derive/inventory")
root,before,after = ARGV
old,newer = [before,after].map do |dir|
  slots = {}
  Inventory.measure(root,dir).each do |row|
    row[:slots].times do |i|
      key = row.values_at(:key,:path,:sha,:site) + [i]
      raise "duplicate" if slots.key?(key)
      slots[key] = row[:types]&.fetch(i)
    end
  end
  slots
end
raise "denominator changed" unless old.keys.sort_by(&:inspect) == newer.keys.sort_by(&:inspect)
changes = old.filter_map do |key,t|
  v = newer.fetch(key)
  next if t == v
  label = if !v || !Inventory.concrete?(v)
    :unresolved
  elsif t == "untyped"
    :outer
  elsif t && t.match?(/\buntyped\b/)
    :nested
  else
    :other
  end
  {key:,before:t,after:v,label:}
end
puts JSON.pretty_generate({slots:old.size,counts:changes.map { _1[:label] }.tally,changes:})
