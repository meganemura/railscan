# frozen_string_literal: true
require "json"

# Compare the exact same method and call populations across experiments.
def slots(rows)
  rows.flat_map do |r|
    r.fetch("slots").each_with_index.map { |t,i| [[*r.values_at("file","line","sha","key"),i],t] }
  end.to_h
end

def compare(left,right)
  raise "position drift" unless left.size == right.size && left.keys.all? { right.key?(_1) }
  changes = left.keys.select { left[_1] != right[_1] }
  {count: right.values.count(&:itself), total: right.size, gained: changes.reject { left[_1] },
   lost: changes.reject { right[_1] }, changed: changes.select { left[_1] && right[_1] }}
end

def calls(data)
  data.fetch("calls").group_by(&:first).flat_map do |key,rows|
    rows.sort_by { _1[1] }.each_with_index.map { |row,i| [[key,i],row[1] == "typed"] }
  end.to_h
end

def report(a,b)
  left = slots(a["rows"])
  right = slots(b["rows"])
  changes = compare(left,right)
  readers = compare(calls(a),calls(b))
  notes = a.fetch("notes").to_h
  extra = b.fetch("notes").sum { |k,n| [n-notes.fetch(k,0),0].max }
  summary = ->(d) { d.transform_values { |x| x.is_a?(Array) ? x.size : x } }
  vars = ->(r) { r["results"]["variables"].to_h { |v| [v.values_at("owner","name"),v["type"]] } }
  {slots: summary.call(changes), calls: summary.call(readers), ivars: summary.call(compare(vars.call(a),vars.call(b))),
   args: right.count { |k,v| k.last.positive? && v }, returns: right.count { |k,v| k.last.zero? && v },
   grades: b["rows"].map { _1["state"] }.tally, diagnostics: b["notes"].sum(&:last), added_notes: extra,
   losses: changes[:lost] + readers[:lost], changes: changes[:changed]}
end

base = JSON.parse(File.read(ARGV.shift)).fetch("before")
ARGV.each do |path|
  data = JSON.parse(File.read(path))
  puts JSON.generate(file: path, overall: report(base,data["after"]), incremental: report(data["before"],data["after"]))
end
