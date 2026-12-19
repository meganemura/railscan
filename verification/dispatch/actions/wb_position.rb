require "rbs"
require "json"
require "digest"
require "prism"
require "fileutils"
root,full,index,prior,out=ARGV
raise if File.exist?(out)
ledger=JSON.parse(File.read(index))
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot==ledger["boot"] && JSON.parse(File.read(prior+".json"))["boot"]==boot
facts=JSON.parse(File.read(full+"/facts.json"))
models=facts["models"].to_h { [_1["name"],_1] }
paths=facts["inputs"]["files"]
concern="app/models/concerns/positionable.rb"
sha=Digest::SHA256.file("#{root}/#{concern}").hexdigest
raise unless sha==paths[concern] && sha=="03e80410a78f3c46e301dafa6e76c96b3911e37402ee6e63cae516116f46833a"
hosts=ledger["rows"].select { _1["owner"]=="Positionable::ClassMethods" && _1["name"]=="positioned_within" }
raise unless hosts.size==1 && hosts.first["hold"].empty?
host=hosts.first.fetch("host")
model=models.fetch(host)
path=model["path"]
src=File.read("#{root}/#{path}")
raise unless Digest::SHA256.hexdigest(src)==paths[path]
cl=Prism.parse(src).value.statements.body.first
dsl=cl.body.body.grep(Prism::CallNode).select { _1.name==:positioned_within }
raise unless dsl.size==1 && !dsl.first.receiver
args=dsl.first.arguments.arguments
raise unless args.size==2 && Prism::SymbolNode===args.first && Prism::KeywordHashNode===args.last
kw=args.last.elements.to_h { |pair| raise unless Prism::SymbolNode===pair.value; [pair.key.unescaped,pair.value.unescaped] }
raise unless kw.keys.sort==%w[association filter] && args.last.elements.size==2
parent=args.first.unescaped
link=model["associations"].find { _1["name"]==parent && _1["macro"]=="belongs_to" }
target=models.fetch(link["model"])
back=target["associations"].find { _1["name"]==kw["association"] && _1["model"]==host && _1["collection"] && !_1["held"] && _1["extensions"]==[] }
raise unless back && back["foreign_key"]==link["foreign_key"]
scopes=[kw["filter"],"positioned","before","after"]
scopes.each do |name|
  raise unless model["class_method_owners"][name]=={"owner"=>host,"singleton"=>true}
  raise unless model["relation_methods"].any? { _1["name"]==name && _1["visibility"]=="public" }
end
column=model["attributes"].find { _1["name"]=="position_score" }
raise unless column["reads"]=="::Float"
ids=[sha,paths[path],"stable host",host+":positioned_within"]
base=ids+["#{host}##{parent}"]
all=base+["#{target["name"]}##{back["name"]}",kw["filter"],"positioned","ungrouped relation"]
other=all+["excluding"]
ordinal=other+["before","count","Integer#+"]
plans=[]
add=lambda { |name,type,deps,generated=false| plans << {name:,type:,ids:deps,generated:} }
add.call("positioning_parent","::#{target["name"]}?",base,true)
add.call("all_positioned_siblings","::#{host}::ActiveRecord_Relation",all,true)
add.call("other_positioned_siblings","::#{host}::ActiveRecord_Relation",other,true)
add.call("previous","::#{host}?",other+%w[before last])
add.call("next","::#{host}?",other+%w[after first])
add.call("ordinal_position","::Integer",ordinal)
add.call("position_as_percentage","::Float",ordinal+%w[to_f Float#/])
%w[start end].each do |side|
  add.call("position_at_"+side,"(::Integer | ::Float)",all+["position_score",side=="start" ? "minimum" : "maximum","assignment RHS"])
end
add.call("rebalance_required?","bool?",ids+["closed ivar writes"])
add.call("move_to_position","bool?",base+["with_lock","transaction","remember_to_rebalance_positions","stable block self"])
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }
FileUtils.cp_r(prior,out)
changes.group_by { _1[:generated] }.each do |generated,group|
  file=out+"/"+(generated ? path.delete_prefix("app/models/").sub(/\.rb$/,".rbs") : "positionable.rbs")
  sig=File.read(file)
  owner=generated ? host : "Positionable"
  decl=RBS::Parser.parse_signature(sig).last.find { _1.name.to_s=="::"+owner }
  group.map do |row|
    methods=decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.kind==:instance && _1.name.to_s==row[:name] }
    raise unless methods.size==1 && methods.first.overloads.size==1
    loc=methods.first.overloads.first.method_type.type.return_type.location
    raise unless loc.source=="untyped"
    [loc.start_pos,loc.end_pos,row[:type]]
  end.sort.reverse_each { |a,b,t| sig[a...b]=t }
  RBS::Parser.parse_signature(sig)
  File.write(file,sig)
end
File.write(out+".json",JSON.pretty_generate({boot:,plans:,changes:,link:,back:,column:,scopes:,hosts:,entry:dsl.first.slice,
  verified:false,rename:false,assumes:["single known host, lookup and captured symbols unchanged, no method replacement","held parent yields declared model or nil, nil stops sibling path, ordinary AR relation operations without grouping","normal lock and rollback, numeric aggregates Float or nil, no hidden ivar writes"]}))
p changes.group_by { _1[:generated] }.transform_values(&:size)
