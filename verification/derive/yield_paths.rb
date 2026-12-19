require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="b2428c47253a9319d66928fe76447931bda1677b5516ec1c06eece94c290cc86"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="12b0b19b1411c9c51a5015d8fd1006ff586292f85110d6b815af867418a94eaf"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
laws={
 dispatch:"pinned ordinary targets; no nonlocal control through blocks",
 cache:"Story argument, body nullable text, blank? filters nil and blank strings",
 ribbon:"around_action yields once, @ribbon remains ReadRibbon, bump returns bool",
 transaction:"ActiveRecord transaction forwards last result and catches Rollback as nil",
 enqueue:"CreateStoryCardJob.perform_later returns job or false",
 response:"preview/render String, redirect status Integer",
 notes:"String reasons, tattle_on_held! returns ModNote"
}
plans=[]
add=lambda do |id,args,deps,t,block=""|
  r=defs.fetch(id)
  raise unless r[:signature].map(&:first)==["req"]*args.size
  plans << {id:id,args:args,deps:[:dispatch]+deps,tree:t,body:r[:body],block:block}
end
prior_type=lambda do |owner,side,name|
  found=rows.select { _1[:key]==[owner,side,name] }
  raise unless found.one?
  a.fetch(found.first[:slots].last[:index]).last
end
raise unless prior_type.call("::ReadRibbon","instance","bump")=="bool"
raise unless prior_type.call("::ModNote","singleton","tattle_on_held!")=="::ModNote"
raise unless prior_type.call("::StoriesController","instance","preview")=="::String"
raise unless defs.fetch(994)[:node].body.body.map(&:type)==[:local_variable_write_node,:if_node,:if_node,:true_node]
raise unless defs.fetch(246)[:node].body.body[-2].type==:yield_node
add.call(994,["::Story"],[:cache],fork.call(leaf.call("bool"),leaf.call("bool")),"?{ (::String) -> void } ")
add.call(246,[],[:ribbon],leaf.call("bool"),"{ () -> void } ")
tx={attempt:{body:leaf.call("::CreateStoryCardJob","false"),handler:leaf.call("nil")}}
add.call(222,[],[:response,:transaction,:enqueue],fork.call(leaf.call(s,"::Integer"),tx))
add.call(1072,[],[:notes],fork.call(leaf.call("nil"),leaf.call("::ModNote")))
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
  text << "#{owner.end_with?("Helper") ? "module" : "class"} #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{p[:args].join(", ")}) #{p[:block]}-> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/yields.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
