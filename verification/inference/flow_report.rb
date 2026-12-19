# frozen_string_literal: true
require "json"

def compare(before, after)
  raise "position drift" unless before.keys.sort_by(&:to_s) == after.keys.sort_by(&:to_s)
  delta = after.keys.select { before[_1] != after[_1] }
  {total: before.size, from: before.values.count(&:itself), to: after.values.count(&:itself),
   added: delta.reject { before[_1] }, lost: delta.reject { after[_1] },
   changed: delta.select { before[_1] && after[_1] }}
end

def metrics(run)
  defs = run.fetch("defs")
  rows = run.fetch("results")
  methods = rows.fetch("methods").to_h { |m| [m.values_at("owner","singleton","name"),m["type"]] }
  vars = rows.fetch("variables").to_h { |v| [v.values_at("owner","name"),v["type"]] }
  sites = run.fetch("calls").group_by(&:first)
  calls = sites.flat_map do |pos, group|
    group.sort_by { _1[1] }.each_with_index.map { |row,i| [[pos,i],row[1] == "typed"] }
  end.to_h
  raise unless calls.size == run["calls"].size && methods.size == rows["methods"].size && vars.size == rows["variables"].size
  puts JSON.generate(grades: defs.map { _1["grade"] }.tally, args: [defs.sum { _1["params"] },defs.sum { _1["n"] }],
                     returns: [defs.count { _1["returns"] },defs.count { !_1["constructor"] }], notes: run.fetch("notes").sum(&:last))
  [methods,vars,calls]
end

ARGV.each do |file|
  a,b = JSON.parse(File.read(file)).values_at("before","after")
  metrics(a).zip(metrics(b)).each { |x,y| puts JSON.generate(compare(x,y)) }
  notes = ->(run) { run["notes"].to_h }
  puts JSON.generate(added_notes: notes[b].sum { |k,n| [n - notes[a].fetch(k,0),0].max })
end
