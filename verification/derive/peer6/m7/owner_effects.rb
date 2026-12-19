require "json"
require "prism"
require "digest"
require "rbs"
dir=ARGV.fetch(0)
src="verification/targets/lobsters/app/models/search.rb"
raise unless Digest::SHA256.file(src).hexdigest=="e5a770d7218b0b8eab8de38d9416699c2fc1c78f79cac53a2fac509d817ea02d"
base=JSON.load_file("#{dir}/closure_inputs.json").first.to_h{|r|[r.fetch("key"),r.fetch("deps")]}
klass=Prism.parse_file(src).value.statements.body.first
reads=Hash.new{|h,k|h[k]=[]}
writes=Hash.new{|h,k|h[k]=[]}
klass.body.body.each do |n|
  if Prism::CallNode===n && n.name==:attr_reader
    n.arguments.arguments.each{|arg|reads[arg.unescaped]<<"@#{arg.unescaped}"}
  end
  next unless Prism::DefNode===n
  k=n.name.to_s
  n.body.breadth_first_search do |x|
    case x
    when Prism::InstanceVariableReadNode then reads[k]<<x.name.to_s
    when Prism::InstanceVariableWriteNode then writes[x.name.to_s]<<k
    when Prism::InstanceVariableOrWriteNode
      reads[k]<<x.name.to_s
      writes[x.name.to_s]<<k
    else
      raise x.type.to_s if x.type.to_s.include?("instance_variable")
    end
    false
  end
end
reads.each_value(&:uniq!)
writes.each_value(&:uniq!)
raise unless reads.values.flatten.uniq.sort==writes.keys.sort
raise unless writes.fetch("@results").sort==%w[initialize invalid perform! results]
raise unless reads.fetch("perform_story_search!").include?("@searcher")
def close_graph(g,cut)
  lost=cut.to_h{|k|[k,0]}
  g.size.times do
    prev=lost.dup
    g.each{|k,ds|lost[k]||=prev.fetch(ds.find{|d|prev.key?(d)})+1 if ds.any?{|d|prev.key?(d)}}
    break if lost==prev
  end
  g.map{|k,ds|{key:k,deps:ds,live:!cut.include?(k),keep:!lost.key?(k),rank:lost.fetch(k,0)}}
end
def entries(text)
  RBS::Parser.parse_signature(text).last.flat_map do |d|
    d.members.map{|m|{owner:d.name.to_s,name:m.name.to_s,signatures:m.overloads.map{|o|o.method_type.to_s}}}
  end
end
bundle=File.read("#{dir}/search_bundle.rbs")
require File.expand_path(src)
probe=Search.allocate
probe.instance_variable_set(:@q,"query")
probe.instance_variable_set(:@page,1)
before=probe.q
patch=Module.new do
  def page
    @q=42
    super
  end
end
probe.singleton_class.prepend(patch)
raise unless before=="query" && probe.page==1 && probe.q==42
scenarios={"no_change"=>[[],[]],"pure_page"=>[["page"],[]],"mutating_page"=>[["page"],["@q"]],
  "unknown_page"=>[["page"],writes.keys],"external_cache"=>[[],["@results"]]}
writes.each_key{|k|scenarios[k]=[[],[k]]}
cases=scenarios.map do |name,(cut,taint)|
  graph=base.transform_values(&:dup)
  reads.each{|k,rs|graph.fetch(k).concat(rs).uniq!}
  writes.each{|k,ws|graph[k]=ws.dup}
  nodes=close_graph(graph,cut+taint)
  lost=nodes.reject{|n|n[:keep]}.map{|n|n[:key]}
  lines=bundle.lines
  RBS::Parser.parse_signature(bundle).last.each do |d|
    next unless d.name.to_s=="::Search"
    d.members.each{|m|lines[m.location.start_line-1]="" if lost.include?(m.name.to_s)}
  end
  raw=lines.join
  File.write("#{dir}/#{name}.rbs",raw) if %w[mutating_page unknown_page].include?(name)
  {name:,nodes:,actual:entries(raw),taint:cut+taint}
end
p cases.first(5).map{|r|[r[:name],r[:actual].size]}
File.write("#{dir}/effects_graph.json",JSON.generate({calls:base.flat_map{|k,ds|ds.map{|v|[k,v]}},reads:reads.flat_map{|k,rs|rs.map{|v|[k,v]}},
  writes:writes.flat_map{|k,ws|ws.map{|v|[k,v]}},cases:cases}))
