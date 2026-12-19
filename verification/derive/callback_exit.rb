require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="4abf1a5159f9303b1f5e8569b909a115cd9bc38216c010180c0a6cf24b8ce6af"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="85db3d3a4a5568d0ecf3f5545170a3968803394f150ddfed2dc8565cc70bd264"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
laws={
 dispatch:"pinned callback targets and ordinary returns only",
 domain:"prior refresh_origins! normal return",
 address:"Mail::Address domain String or nil, link String when include? succeeds",
 logit:"Float column and ordinary Float arithmetic; compatible cache entries",
 collision:"Integer#times completes or returns from enclosing method; raise has no normal exit"
}
plans=[586,617,631,666,669].map do |id|
  r=defs.fetch(id)
  raise unless r[:signature].empty?
  deps=[:dispatch]
  node=r[:node].body
  tree=case id
  when 586
    deps << :domain
    prior_row=rows.find { _1[:key]==["::Domain","instance","refresh_origins!"] }
    raise unless a.fetch(prior_row[:slots].last[:index]).last=="nil"
    fork.call(leaf.call("nil"),leaf.call("nil"))
  when 617
    deps << :address
    fork.call(leaf.call(s,"nil"),leaf.call(s))
  when 631
    deps << :logit
    raise unless File.read("#{root}/db/schema.rb").include?('t.float "logit", null: false')
    {memo:{old:leaf.call("::Float"),rhs:leaf.call("::Float")}}
  else
    deps << :collision
    loop_node,tail=node.body
    raise unless node.body.size==2 && loop_node.name==:times && tail.name==:raise
    guard=loop_node.block.body.body.last
    raise unless Prism::UnlessNode===guard && guard.statements.body.one? &&
      Prism::ReturnNode===guard.statements.body.first && !guard.statements.body.first.arguments
    leaf.call("nil")
  end
  {id:id,args:[],deps:deps,tree:tree,body:r[:body]}
end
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
File.write("#{out}/callback.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
