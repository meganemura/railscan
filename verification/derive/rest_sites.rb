require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="30938b8ea08f5b47dd7c6f5232ea1315ba1ab7fa5c9364a4c44bda520c7a7c6a"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="dce93d40d264604d596d41adf0df08f4d9fc65bcbd72ac673dd1e176368ecde2"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
laws={
 dispatch:"pinned ordinary targets and no hidden frame access or nonlocal exit",
 columns:"literal column symbols at both include sites, Module.new returns module",
 system:"Kernel.system exception:true returns true or raises; static analysis only",
 shard:"SolidCache with_shard returns block value, SQLite3 adapter and checkpoint bound",
 origin:"successors.first is Origin or nil; banned? boolean on successful completion",
 constructor:"StoryImage.new called from controller first! and CreateStoryCardJob Story contract",
 file:"ActionPack 8.1.4.1 response.send_file returns FileBody, head returns true"
}
sites=Dir.glob("#{root}/app/**/*.rb").sort.flat_map do |f|
  File.readlines(f).each_with_index.filter_map do |line,i|
    [f.delete_prefix(root+"/"),i+1,line.strip] if line.match?(/FullTextSearch\[|StoryImage\.new|\.merge_into!\(/)
  end
end
cols=sites.filter_map do |_,_,line|
  next unless line.include?("FullTextSearch[")
  call=Prism.parse(line).value.statements.body.first.arguments.arguments.first
  raise unless call.name==:[] && call.receiver.slice=="FullTextSearch"
  call.arguments.arguments.map { raise unless Prism::SymbolNode===_1; _1.slice }
end
raise unless cols.size==2 && sites.size==5
plans=[]
add=lambda do |id,args,dep,tree|
  r=defs.fetch(id)
  raise unless r[:signature].map(&:first)==(args.empty? ? [] : [%i[columns system shard].include?(dep) ? "rest" : "req"])
  plans << {id:id,args:args,deps:[:dispatch,dep],tree:tree,body:r[:body]}
end
[427,444].each do |id|
  body=defs.fetch(id)[:node].body
  walk=lambda do |n|
    raise if Prism::LocalVariableReadNode===n && n.name==:args
    raise if %i[forwarding_super_node forwarding_arguments_node].include?(n.type)
    n.compact_child_nodes.each { walk.call(_1) }
  end
  walk.call(body)
end
raise unless defs.fetch(427)[:node].body.body.last.arguments.arguments.last.elements.any? { _1.key.slice=="exception:" && Prism::TrueNode===_1.value }
add.call(427,[nil],:system,leaf.call("true"))
checkpoint=a.fetch(446).last
raise unless checkpoint=="nil | ::Array[::Hash[::String, ::Integer]]"
add.call(444,[nil],:shard,leaf.call(*checkpoint.split(" | ")))
add.call(610,[cols.flatten.uniq.join(" | ")],:columns,leaf.call("::Module"))
add.call(805,["::Origin | nil"],:origin,leaf.call("bool"))
add.call(976,["::Story"],:constructor,leaf.call("void"))
file=leaf.call("::ActionDispatch::Response::FileBody")
add.call(253,[],:file,fork.call(file,fork.call(file,leaf.call("true"))))
plans.last[:deps] << :constructor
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
    next if t.nil? || t=="void"
    idx=slot[:index]
    raise if a[idx].last
    a[idx][1]=t
  end
  next if p[:args].include?(nil)
  args=p[:id]==610 ? "*(#{p[:args].first})" : p[:args].join(", ")
  text << "#{p[:id]==610 ? "module" : "class"} #{owner}\n  #{p[:id]==976 ? "private " : ""}def #{side=="singleton" ? "self." : ""}#{name}: (#{args}) -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/rest.json",JSON.pretty_generate({sites:sites,cols:cols,plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
