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
rows.select { _1["after"]=="unknown_return" && _1["call"]=="delete_all" }.each do |r|
  owner,kind,name=r["key"]
  path=r["file"]
  src=File.read("#{root}/#{path}")
  sha=Digest::SHA256.hexdigest(src)
  raise unless sha==facts["inputs"]["files"].fetch(path)
  nodes=[Prism.parse(src).value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  fn=nodes.find { Prism::DefNode===_1 && _1.location.start_line==r["line"] }
  next unless fn && fn.name.to_s==name && Prism::StatementsNode===fn.body
  next if fn.slice.match?(/\b(return|break|throw)\b/)
  call=fn.body.body.last
  next unless Prism::CallNode===call && call.name==:delete_all && call.call_operator=="." && !call.arguments && !call.block
  ids=[sha,"Relation#delete_all",owner+":lookup"]
  rel=call.receiver
  if rel.name==:not && rel.receiver.name==:where && !rel.receiver.arguments
    recv=rel.receiver.receiver
    next unless recv && !recv.receiver && !recv.arguments
    hosts=ledger["orders"].select { !_1["single"] && _1["ok"] && _1["chain"].include?(owner) }.map { _1["host"] }
    next if hosts.empty?
    evidence=hosts.map { |h| mods.fetch(h)["associations"].find { |a| a["name"]==recv.slice && a["collection"] && !a["held"] && a["extensions"]==[] } }
    next unless evidence.all?
    ids+=["WhereChain#not",*hosts.map { _1+"#"+recv.slice }]
  elsif rel.receiver && mods.key?(rel.receiver.slice) && !rel.arguments
    model=mods.fetch(rel.receiver.slice)
    next unless model["scopes"].include?(rel.name.to_s)
    evidence=model["class_method_owners"].fetch(rel.name.to_s)
    ids << rel.slice
  else
    next
  end
  plans << {key:r["key"],path:,type:"::Integer",line:r["line"],evidence:,ids:}
  ledger["rows"].select { _1["owner"]==owner && !_1["single"] }.each do |caller|
    edge=caller["edges"].find { _1["site"].last==name && _1["hold"].empty? && _1["candidates"]==[owner] }
    next unless edge
    method=nodes.find { Prism::DefNode===_1 && _1.location.start_line==caller["line"] }
    next unless method.body.body.size==1 && Prism::CallNode===method.body.body.first && method.body.body.first.name.to_s==name
    plans << {key:[owner,"instance",caller["name"]],path:,type:"::Integer",edge:,ids:ids+edge["ids"]}
  end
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
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],plans:,changes:,verified:false,rename:false,assumes:["ordinary relation chain, normal delete_all returns affected Integer count, stable lookup and no nonlocal exits"]}))
p changes.map { _1[:key] }
