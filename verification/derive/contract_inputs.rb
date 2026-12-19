require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="8e147c08de1eb3e8347954f28e7279c25a251fa16a8da362feba993497598591"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="3dd6e541a8f8e41af0158e0796082f17e8d3b5f96d09b1911a565b0978e3e37c"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
archive=cut.shift
raise unless Bridge133.sha(archive)=="3ab77f0891b218723110f3c2d530c16a4ba855dd550c26d08993e990a16e26ef"
laws={
 dispatch:"pinned normal calls, no nonlocal returns",
 writer:"TypeID < String, ordinary generated ActiveRecord writer returns raw supplied input",
 store:"value_for and put contracts; required block accepts Proc and returns a put-compatible value",
 thread:"ordinary Integer limit and bool flag, accessible_to_user accepts User or nil; omitted for_user may raise",
 pluck:"nullable bigint thread_id, no additional projections; negative slice length may return nil"
}
plans=[]
add=lambda do |id,args,deps,tree,params|
  r=defs.fetch(id)
  raise unless r[:signature].size==args.size
  plans << {id:id,args:args,deps:[:dispatch]+deps,tree:tree,body:r[:body],params:params}
end
raise unless Prism::ForwardingSuperNode===defs.fetch(578)[:node].body.body.last
add.call(578,[s],[:writer],leaf.call(s),"(::String)")
get,put=[675,678].map { |id| defs.fetch(id)[:slots].map { a[_1[:index]].last } }
raise [get,put].inspect unless get==[s,"::Integer?"] && put==[s,"::Integer | ::Float | nil","true"]
block="{ (::Proc) -> #{put[1]} }"
raise unless defs.fetch(687)[:node].slice.include?("value = yield blk")
add.call(687,[get.first,block],[:store],{memo:{old:leaf.call("::Integer"),rhs:leaf.call(*put[1].split(" | "))}},"(::String) { (::Proc) -> (#{put[1]}) }")
raise unless File.read("#{root}/db/schema.rb").include?('t.bigint "thread_id"')
raise unless defs.fetch(1098)[:node].parameters.keywords.map { _1.value.slice }==%w[false user]
add.call(1098,["::Integer","bool","::User | nil"],[:thread,:pluck],leaf.call("::Array[::Integer | nil]","nil"),
  "(::Integer, ?include_submitted_stories: bool, ?for_user: (::User | nil))")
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
  text << "#{owner=="::Token" ? "module" : "class"} #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: #{p[:params]} -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/inputs.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
