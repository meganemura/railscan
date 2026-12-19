require "digest"
require "json"
require "prism"
root,facts,out=ARGV
sha=->(p){Digest::SHA256.file(p).hexdigest}
raise unless sha[facts]=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
f=JSON.parse(File.read(facts))
dsl,host=%w[app/models/concerns/positionable.rb app/models/leaf.rb].map do |file|
  raise unless sha[root+"/"+file]==f.dig("inputs","files",file)
  Prism.parse_file(root+"/"+file).value
end
inv=host.breadth_first_search{|n|Prism::CallNode===n && n.name==:positioned_within}
first,kw=inv.arguments.arguments
raise unless Prism::SymbolNode===first && Prism::KeywordHashNode===kw
bind=kw.elements.to_h do |item|
  raise unless Prism::AssocNode===item && Prism::SymbolNode===item.key && Prism::SymbolNode===item.value
  [item.key.unescaped,item.value.unescaped]
end
raise unless kw.elements.size==2 && bind.keys.sort==%w[association filter]
before=first.unescaped
after=bind["association"]
filter=bind["filter"]
raise unless dsl.breadth_first_search{|n|Prism::CallNode===n && n.location.start_line==20 && n.slice=="send(parent)"}
node=dsl.breadth_first_search{|n|Prism::CallNode===n && n.name==:positioned && n.location.start_line==24}
raise unless node.slice=="positioning_parent.send(association).send(filter).positioned"
one=->(xs){raise unless xs.one?;xs.first}
leaf=one[f["namespaces"].select{|n|n["name"]=="Leaf"}]
raise unless leaf["includes"].include?("Positionable")
%w[positioning_parent all_positioned_siblings].each do |name|
  m=one[leaf["defined_methods"].select{|x|x["name"]==name && !x["singleton"]}]
  raise unless m["visibility"]=="private" && m["parameters"].empty?
end
model=->(n){one[f["models"].select{|m|m["name"]==n}]}
assoc=->(m,key){one[m["associations"].select{|a|a["name"]==key}]}
parent=assoc[model["Leaf"],before]
back=assoc[model[parent["model"]],after]
raise unless parent["macro"]=="belongs_to" && back["macro"]=="has_many" && back["model"]=="Leaf"
raise unless model["Leaf"]["scopes"].include?(filter) && model["Leaf"]["scopes"].include?("positioned")
raise unless model["Leaf"]["proxy_methods"].any?{|m|m["name"]==filter && m["parameters"].empty?}
premises=%w[captured_symbols stable_methods association self_send]
rows=[]
add=->(receiver,name,result,extra) do
  deps=premises+extra
  rows<<{receiver:,name:,result:,deps:,lost:ENV["HOLD"].to_s.split(",") & deps}
end
add["Leaf",before,parent["model"]+"?",[]]
premises+=%w[parent_send]
add["nil",after,"raise",["ordinary_missing"]]
add[parent["model"],after,"Leaf::ActiveRecord_Associations_CollectionProxy",["collection"]]
premises+=%w[collection proxy_send scope]
add["Leaf::ActiveRecord_Associations_CollectionProxy",filter,"Leaf::ActiveRecord_Relation",[]]
add["Leaf::ActiveRecord_Relation","positioned","Leaf::ActiveRecord_Relation",["ordered_scope"]]
File.write(out,JSON.generate({rows:,facts:sha[facts],heads_closed:false,rename:false,verified:false}))
p rows.count{|r|r[:lost].empty?}
