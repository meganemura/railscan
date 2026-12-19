# frozen_string_literal: true
require "json"

# Steep includes a block in its range where Scarp may only include the
# send. Equal starts are candidates only. Preserve full locations and
# retain every ambiguous or unmatched occurrence separately.
def read_positions(path)
  data = JSON.parse(File.read(path))
  raise unless data["state"] == data["updated"]
  data
end
a,b = ARGV.map { read_positions(_1) }
raise unless a.values_at("sources","facts_sha") == b.values_at("sources","facts_sha")
left,right = [a,b].map { |r| r["positions"].group_by { |(path,start,_,name),*| [path,start,name] } }
rows = (left.keys | right.keys).map do |key|
  x,y = left.fetch(key,[]),right.fetch(key,[])
  status = if x.size > 1 && x.tally == y.tally && x.map(&:first).uniq.size == x.size
             "exact_group"
           elsif x.size != 1 || y.size != 1
             "unmatched_or_ambiguous"
           elsif x.first[1] != y.first[1]
             "resolution"
           elsif x.first[2] != y.first[2]
             "declaration"
           elsif x.first[3] != y.first[3]
             "result"
           else
             "same"
           end
  {key:,status:,left:x,right:y}
end
raise unless rows.sum { _1[:left].size } == a["positions"].size && rows.sum { _1[:right].size } == b["positions"].size
puts JSON.pretty_generate({checkers:[a,b].map { _1["checker"] },population:[a,b].map { _1["positions"].size },
  counts:rows.map { _1[:status] }.tally,records:rows.reject { _1[:status] == "same" }})
