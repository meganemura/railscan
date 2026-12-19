require "json"
require "rbs"
require "digest"
dir=ARGV.fetch(0)
def pinned(path,sha)
  s=File.read(path)
  raise path unless Digest::SHA256.hexdigest(s)==sha
  s
end
def decode(s)
  RBS::Parser.parse_signature(s).last.flat_map do |decl|
    decl.members.map do |m|
      owner,name=decl.name.to_s,m.name.to_s
      raise name unless m.kind==:instance && m.visibility==(name=="initialize" ? :private : nil)
      {owner:,name:,signatures:m.overloads.map{|o|o.method_type.to_s}}
    end
  end
end
raw=pinned("#{dir}/search_extended.rbs","868b3e8cc604c4b10568cdee89b96cabd8169527bf5f2cc73575dfe06a6ecd44")
base=JSON.parse(pinned("#{dir}/effects_graph.json","acc3c8236d9eb855117c2ad76eaf60cfd003b3f5bb970cca8ae2468c1bdea6b6"))
graph=base.fetch("cases").first.fetch("nodes").to_h{|n|[n.fetch("key"),n.fetch("deps")]}
original=decode(raw)
search=original.select{|r|r[:owner]=="::Search"}.map{|r|r[:name]}
raise unless search.size==23 && graph.keys.reject{|k|k.start_with?("@")}.sort==search.sort
links=base.values_at("calls","reads","writes").flatten(1)
raise unless links.sort==graph.flat_map{|k,ds|ds.map{|d|[k,d]}}.sort
parts=%w[roots20 attributes search extra0].map{|part|decode(File.read("#{dir}/#{part}.rbs"))}
raise unless parts.flatten(1)==original
File.write("#{dir}/extended_members.json",JSON.generate({parts:,output:original}))
# Reverse breadth-first traversal. A shortest path to a failed dependency
# gives a decreasing rank for each newly removed node.
reverse=graph.keys.to_h{|k|[k,[]]}
links.each{|from,to|reverse.fetch(to)<<from}
remove=RBS::Parser.parse_signature(raw).last.select{|d|d.name.to_s=="::Search"}.flat_map(&:members).to_h do |m|
  raise unless m.location.start_line==m.location.end_line
  [m.name.to_s,m.location.start_line-1]
end
cuts=[[]]+graph.keys.map{|k|[k]}+[["page","@q"],["page"]+graph.keys.grep(/^@/)]
cases=cuts.map.with_index do |taint,i|
  ranks=taint.to_h{|k|[k,0]}
  queue=taint.dup
  until queue.empty?
    child=queue.shift
    reverse.fetch(child).each do |k|
      next if ranks.key?(k)
      ranks[k]=ranks.fetch(child)+1
      queue<<k
    end
  end
  nodes=graph.map{|key,deps|{key:,deps:,live:!taint.include?(key),keep:!ranks.key?(key),rank:ranks.fetch(key,0)}}
  lines=raw.lines
  ranks.each_key{|k|lines[remove.fetch(k)]="" if remove.key?(k)}
  result=lines.join
  actual=decode(result)
  File.write("#{dir}/reduced#{i}.rbs",result)
  {name:taint.join(","),nodes:,taint:,actual:}
end
p cases.select{|c|%w[page @page @q @results_count initialize].include?(c[:name]) || c[:taint].size>1}.map{|c|[c[:name],c[:actual].size]}
File.write("#{dir}/extended_effects.json",JSON.generate(base.merge("cases"=>cases)))
