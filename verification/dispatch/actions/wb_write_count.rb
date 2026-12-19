require "prism"
require "rbs"
require "digest"
require "fileutils"
require "json"
root,full,index,coverage,prior,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
rows=JSON.parse(File.read(coverage))
raise unless rows.size==286 && rows.map { _1["key"] }.uniq.size==286
mods=facts["models"].to_h { [_1["name"],_1] }
plans=[]
rows.select { _1["after"]=="unknown_return" && %w[== update_all].include?(_1["call"]) }.each do |r|
  owner,kind,name=r["key"]
  path=r["file"]
  src=File.read("#{root}/#{path}")
  raise unless Digest::SHA256.hexdigest(src)==facts["inputs"]["files"].fetch(path)
  nodes=[Prism.parse(src).value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  fn=nodes.find { Prism::DefNode===_1 && _1.location.start_line==r["line"] && _1.name.to_s==name }
  next unless fn && Prism::StatementsNode===fn.body && fn.body.body.all? { Prism::CallNode===_1 }
  tail=fn.body.body.last
  compare=tail.name==:==
  next if compare && tail.arguments.slice!="1"
  update=compare ? tail.receiver : tail
  next unless Prism::CallNode===update && update.name==:update_all && update.call_operator=="."
  chain=[]
  rel=update.receiver
  while Prism::CallNode===rel && [:where,:joins].include?(rel.name) && rel.call_operator=="." && !rel.block
    chain << rel.name
    rel=rel.receiver
  end
  next if chain.empty?
  hosts=mods.key?(owner) ? [owner] : ledger["orders"].select { !_1["single"] && _1["ok"] && _1["chain"].include?(owner) }.map { _1["host"] }
  next if hosts.empty?
  target=case rel.slice
  when "self.class"
    hosts if kind=="instance"
  else
    if mods.key?(rel.slice)
      [rel.slice]
    elsif hosts.size==1
      a=mods.fetch(hosts.first)["associations"].find { _1["name"]==rel.slice && _1["collection"] && !_1["held"] }
      [a["model"]] if a
    end
  end
  next unless target
  ids=["Relation#update_all",owner+":lookup",*chain.map { "Relation##{_1}" },*hosts.map { _1+":host" }]
  ids << "Integer#==" if compare
  plans << {key:r["key"],hosts:,target:,path:,line:r["line"],exit:tail.slice,type:compare ? "bool" : "::Integer",ids:}
end
FileUtils.cp_r(prior,out)
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }
changes.each do |p|
  file=out+"/"+p[:path].delete_prefix("app/models/").sub(/\.rb$/,".rbs")
  text=File.read(file)
  owner,_,name=p[:key]
  decl=RBS::Parser.parse_signature(text).last.select { _1.name.to_s=="::"+owner }
  methods=decl.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.kind.to_s==p[:key][1] && _1.name.to_s==name }
  if p[:key][1]=="instance" && methods.empty? && decl.flat_map(&:members).grep(RBS::AST::Members::Include).any? { _1.name.to_s=="::"+owner+"::_Record" }
    methods=RBS::Parser.parse_signature(text).last.select { _1.name.to_s=="::"+owner+"::_Record" }.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s==name }
  end
  raise unless methods.size==1 && methods.first.overloads.size==1
  loc=methods.first.overloads.first.method_type.type.return_type.location
  raise unless loc.source=="untyped"
  text[loc.start_pos...loc.end_pos]=p[:type]
  RBS::Parser.parse_signature(text)
  File.write(file,text)
end
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],plans:,changes:,verified:false,rename:false,assumes:["ordinary relation chain, normal update_all returns affected Integer count, standard equality, stable lookup and no nonlocal exits"]}))
p changes.map { _1[:key] }
