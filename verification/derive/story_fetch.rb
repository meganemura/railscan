require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="2eb49d9f52bce9145e4359a1c6daccfe28bf31197fc68275ba729a415847fd21"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="574d8db5805294d0428ee87abc51b258495a5c0432438327987255dced8ec1c0"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
laws={
 dispatch:"pinned bodies and normal dispatch, no nonlocal exits",
 domain:"Domain#find_or_create_origin bound from prior ledger, URL and domain input String or nil, setter method result distinct from assignment expression",
 net:"String input, try_fetch returns response or nil/false, String pattern match yields offset or nil",
 state:"initialized two-key hash on helper entry, no other writes or escaped mutation",
 html:"Nokogiri text and String slicing String or nil, canonical target text String",
 pdf:"ordinary PDF metadata Title String or absent/nil; reject non-text metadata",
 url:"model URL reader String or nil"
}
plans=[]
add=lambda do |id,args,deps,tree|
  r=defs.fetch(id)
  raise unless r[:signature].map(&:first)==["req"]*args.size && r[:key].first=="::Story"
  plans << {id:id,args:args,deps:[:dispatch]+deps,tree:tree,body:r[:body]}
end
domain=rows.fetch(rows.index { _1[:key]==["::Domain","instance","find_or_create_origin"] })
raise unless domain[:slots].map { a[_1[:index]].last }==["::String | nil","::Origin | nil"]
origin=fork.call({put:{rhs:leaf.call("::Origin","nil")}},{put:{rhs:leaf.call("nil")}})
add.call(959,["::String | nil"],[:domain],origin)
add.call(961,["::String | nil"],[:domain],fork.call(leaf.call("nil"),origin))
raise unless Prism::AndNode===defs.fetch(971)[:node].body.body.last
add.call(971,[s],[:net],fork.call(leaf.call("false","nil"),leaf.call("::Integer","nil")))
record=leaf.call("{ url: ::String | nil, title: ::String | nil }")
deps=[:state,:html,:pdf,:url,:net]
[967,968].each { add.call(_1,[],deps,record) }
add.call(969,[],deps,{memo:{old:record,rhs:{attempt:{body:record,handler:record}}}})
Dir.mkdir(out)
file="#{out}/trees.json"
File.write(file,JSON.generate(plans.map { _1[:tree] }))
rule="#{__dir__}/ActionTree.lean"
log,ok=Open3.capture2e("lean","--run",rule,file)
raise log unless ok.success?
bounds=JSON.parse(log.lines.last)
raise unless bounds.size==plans.size
text=File.read("#{prior}/candidate.rbs")
plans.zip(bounds).each do |p,ts|
  next unless (p[:deps].map(&:to_s)&cut).empty?
  r=defs.fetch(p[:id])
  owner,side,name=r[:key]
  ret=ts.join(" | ")
  p[:result]=ret
  r[:slots].zip(p[:args]+[ret]).each do |slot,t|
    idx=slot[:index]
    raise if a[idx].last
    a[idx][1]=t
  end
  text << "#{owner.end_with?("Helper") ? "module" : "class"} #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{p[:args].join(", ")}) -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/fetch.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
