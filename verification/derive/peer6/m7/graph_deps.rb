require_relative "concern_read"
dir = ARGV.fetch(0)
def pinned(dir,name,sha)
  raw = File.read("#{dir}/#{name}")
  raise name unless Digest::SHA256.hexdigest(raw) == sha
  raw
end
base = JSON.parse(pinned(dir,"many_tests.json","ee659335ac51a1d16420e746a285b27a4327fa84a47c9e09c643e4856597d3fb"))
graph = JSON.parse(pinned(dir,"many_graph.json","dbb22285711542c26147533bc5ef19db094a665cd11a0238f4f3427f93e3b7e9"))
pinned(dir,"many_columns.json","5858cd88e4aa59b0aff0d73acce0c437da9add80776d7b03555d4f2da4006eb6")
raw = pinned(dir,"graph.rbs","d3f8a9ea6d6b7d8112f23bc8bceda83a80aa565e85a495b8347207d3b0718429")
rows = decode(raw)
needs = {}
graph.each do |r|
  owner, names, target = r.values_at("owner","names","target")
  site = "#{owner}##{names.first}"
  route = ["binding:#{site}","route:#{site}","routeColumn:#{target}.id"]
  current = owner
  r.fetch("chain").reverse_each do |child,(fk,pk)|
    route << "routeColumn:#{current}.#{fk}" << "routeColumn:#{child}.#{pk}"
    current = child
  end
  raise unless current == target
  names.drop(1).each_with_index do |name,j|
    i = rows.index { |o,n,k,_| [o,n,k] == ["::#{owner}",name,:instance] }
    kind = j == 1 ? "idsClean" : "recordsClean"
    needs[i] = route + [kind,"#{kind}:#{site}","local:#{i}"]
  end
end
raise unless needs.keys == (964...1042).to_a
tests = base.to_h
needs.values.flatten.uniq.each { |name| tests[[name]] ||= [] }
cases = tests.map { |cut,old| [cut,old + needs.filter_map { |i,deps| i unless (deps & cut).empty? }] }
p cases.select { |cut,_| cut.first&.start_with?("routeColumn:") }.max_by { |_,lost| lost.size }.then { |k,v| [k,v.size] }
File.write("#{dir}/graph_tests.json",JSON.generate(cases))
