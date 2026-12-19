require_relative "bridge133"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="996af4f5b2f50c0c1e486e83028e095b40a0bfda97e8ae4aea6249fc1f71b5e9"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="93ebd8a8032cd8ac626009641ae5e667dca8915771ff3597ef1f7ce4f6b44cf2"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
sites=[]
rows.each do |r|
  walk=lambda do |n|
    if Prism::CallNode===n && n.name==:new && n.receiver&.slice=="ShortId"
      raise unless n.arguments.slice=="self.class" && r[:key][1]=="instance"
      sites << [r[:key].first,r[:path],n.location.start_offset,n.slice]
    end
    n.compact_child_nodes.each { walk.call(_1) }
  end
  walk.call(r[:node])
end
models=sites.map(&:first).uniq.sort
raise sites.inspect unless models==%w[::Comment ::Hat ::Message ::ModMail ::Story]
klass=models.map { "singleton(#{_1})" }.join(" | ")
laws={"calls"=>"ordinary concrete self.class, no STI, CandidateId receives forwarded klass",
      "construct"=>"ordinary new invokes initialize and returns fresh instance",
      "string"=>"Utils.random_str and downcase give String",
      "state"=>"after initialize and only String writes via id=, no other heap mutation"}
raise unless (cut-laws.keys).empty?
text=File.read("#{prior}/candidate.rbs")
plans=[]
{847=>[klass,nil],849=>["::ShortId::CandidateId"],851=>[klass,nil],852=>["::String"],853=>["::String"]}.each do |id,types|
  r=rows.find { _1[:slots].last[:index]==id }
  owner,side,name=r[:key]
  init=name=="initialize"
  raise unless side=="instance" && r[:signature]==(init ? [["req","klass"]] : [])
  deps={847=>%w[calls],849=>%w[calls construct],851=>%w[calls],852=>%w[string state construct],853=>%w[string]}.fetch(id)
  plans << {id:id,body:r[:body],deps:deps,types:types}
  next unless (cut&deps).empty?
  r[:slots].zip(types).each do |slot,t|
    i=slot[:index]
    raise if a[i].last
    a[i][1]=t
  end
  text << "class #{owner}\n  #{init ? "private " : ""}def #{name}: (#{types[0...-1].join(", ")}) -> #{types.last || "void"}\nend\n"
end
Dir.mkdir(out)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/short.json",JSON.pretty_generate({sites:sites,laws:laws,plans:plans,cut:cut,verified:[]}))
p a.count(&:last)
