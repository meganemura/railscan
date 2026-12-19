require "json"
require "prism"
require "digest"
dir=ARGV.fetch(0)
path="verification/targets/lobsters/app/models/search.rb"
raise unless Digest::SHA256.file(path).hexdigest=="e5a770d7218b0b8eab8de38d9416699c2fc1c78f79cac53a2fac509d817ea02d"
klass=Prism.parse_file(path).value.statements.body.first
require File.expand_path(path)
defs=klass.body.body.grep(Prism::DefNode)
plan=JSON.load_file("#{dir}/owner_plan.json").select{|r|r.first=="Search"}
outputs=plan.map{|r|r[1]}
graph=outputs.to_h{|k|[k,[]]}
defs.each{|d|graph[d.name.to_s]=[]}
defs.each do |d|
  m=if d.name==:initialize
    raise unless Search.private_method_defined?(d.name)
    Search.instance_method(d.name)
  else
    Search.public_instance_method(d.name)
  end
  raise unless m.owner==Search && m.source_location==[File.expand_path(path),d.location.start_line]
  d.body.breadth_first_search do |n|
    if Prism::CallNode===n && (!n.receiver || Prism::SelfNode===n.receiver) && graph.key?(n.name.to_s)
      graph[d.name.to_s]<<n.name.to_s
    end
    false
  end
  graph[d.name.to_s].uniq!
end
# Initializer writes are premises of field reads. Track the cache producer
# even though a hit does not call it in the current invocation.
plan.select{|r|r[5].between?(10,11)}.each{|r|graph[r[1]]<<"initialize"}
graph.fetch("invalid_because")<<"invalid"
graph.fetch("results").concat(%w[invalid initialize])
def certify(graph,missing)
  lost=missing.to_h{|k|[k,0]}
  loop do
    old=lost.dup
    graph.each do |key,deps|
      bad=deps.filter_map{|k|old[k]}.min
      lost[key]||=bad+1 if bad
    end
    break if lost==old
  end
  graph.map{|key,deps|{key:,deps:,live:!missing.include?(key),keep:!lost.key?(key),rank:lost.fetch(key,0)}}
end
keys=graph.keys
graphs=([[]]+keys.map{|k|[k]}).map{|missing|certify(graph,missing)}
report=keys.zip(graphs.drop(1)).to_h.transform_values{|g|g.reject{|r|r[:keep]}.map{|r|r[:key]} & outputs}
raise unless report.fetch("page").sort==%w[page perform! perform_comment_search! perform_story_search! results]
p [keys.size,outputs.size,report["page"],report["per_page"],report["searcher"]]
graphs << certify({"a"=>["b"],"b"=>["a"]},[])
graphs << certify({"a"=>["b"],"b"=>["a"]},["b"])
File.write("#{dir}/closure_inputs.json",JSON.generate(graphs))
File.write("#{dir}/closure_report.json",JSON.pretty_generate(report))
