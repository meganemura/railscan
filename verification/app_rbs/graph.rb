# frozen_string_literal: true
require "json"
require "digest"
require "tsort"

data, sites, out = ARGV
g = JSON.parse(File.read(data))
s = JSON.parse(File.read(sites))
abort "different inventory" unless g.fetch("manifest") == s.fetch("manifest") &&
  s.fetch("manifest") == "a7bf61c9135f71ad402894e167fb5ebdab0d0de0a6d37eb071800935f422b5c1" &&
  s.fetch("gaps").empty? && [s.fetch("files"),s.fetch("calls").length] == [324,25]
edges, missing, sensitivity = g.fetch_values("edges","unresolved","sensitivity")
abort "changed dependencies" unless Digest::SHA256.hexdigest(JSON.generate(edges.sort)) == "527426e28cdac45619f178cb6b5983bba2d8884a893abe4391921f43a90b0435"
leaves = (edges.values.flatten.uniq - edges.keys).sort
names = leaves + TSort.tsort(edges.keys.method(:each), ->(k,&b) { (edges.fetch(k) & edges.keys).each(&b) })
raise unless [leaves.size,edges.size] == [159,140] && leaves == sensitivity.keys.sort && edges.keys.sort == missing.keys.sort
index = names.each_with_index.to_h
rows = names.map do |name|
  id = index.fetch(name)
  next {deps: [], gaps: [id]} if id < leaves.length
  absent = missing.fetch(name).map do |key, reason|
    raise unless reason == "not_supplied" && leaves.include?(key)
    key
  end.sort
  raise unless absent == leaves.select { sensitivity.fetch(_1).include?(name) }
  {deps: edges.fetch(name).map { index.fetch(_1) }, gaps: absent.map { index.fetch(_1) }}
end
sensitivity.each_value { |nodes| raise unless (nodes - edges.keys).empty? && nodes == nodes.uniq }
File.write(out,JSON.generate([leaves.length,rows]))
# Delete one propagated gap, invent one and close an unsupported cycle.
i = rows.index { !_1[:deps].empty? }
[:omit,:invent,:cycle].each do |t|
  altered = rows.dup
  r = rows.fetch(i)
  altered[i] = case t
               when :omit then r.merge(gaps: r[:gaps].drop(1))
               when :invent then r.merge(gaps: r[:gaps]+[leaves.length])
               when :cycle then r.merge(deps: [i])
               end
  File.write("#{out}.#{t}",JSON.generate([leaves.length,altered]))
end
warn "affected pairs #{sensitivity.values.sum(&:length)} of #{edges.size*leaves.size}"
sites = s.fetch("calls").select { _1["factory"] == "domain" }.sort_by { _1.fetch("position").first }
raise unless sites.map { _1.fetch("position").first } == [66,67,79,90,99]
whole = index.fetch("rename/find_or_create_origin")
keys = sites.map { [_1.fetch("path"),*_1.fetch("message")].join("@") }
spec = keys.map do |k|
  [index.fetch("receiver/#{k}"),index.fetch("edit/#{k}"),whole,
    index.fetch("strategy/domain"),index.fetch("destination/#{k}"),index.fetch("scope/#{k}")]
end
File.write("#{out}.sites",JSON.generate(spec))
