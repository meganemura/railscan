require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="ccd1c3b4128d0c784a341a04fb5a7626604bae5a5392429e44bd7af561bf96e3"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="db465480f2b14adaaf4f4672520cd0858750aa4090bb9019a41ae66f4dafe30d"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
laws={
 dispatch:"pinned ordinary view dispatch and implicit super forwards bound locals",
 tag:"ActionView TagHelper nil name builder, valid String/Symbol name SafeBuffer; link options from view",
 errors:"ordinary form models and raw(String) returns SafeBuffer",
 cabinet:"moderator User or nil; required block completes without break/throw/nonlocal return"
}
spec=Gem::Specification.find_by_name("actionview","8.1.4.1")
path=File.join(spec.full_gem_path,"lib/action_view/helpers/tag_helper.rb")
raise unless Bridge133.sha(path)=="237a725fd719c0ba0c8330a60979ef15eb77733ccf725fe3717cce2698d50673"
sites=Dir.glob("#{root}/app/views/**/*.erb").sort.flat_map do |f|
  File.readlines(f).each_with_index.filter_map do |line,i|
    [f.delete_prefix(root+"/"),i+1,line.strip] if line.match?(/<%=?\s*(errors_for\b|as_user\b|tag :link|tag\.details)/)
  end
end
models={"@mod_note"=>"ModNote","story"=>"Story","@domain"=>"Domain","comment"=>"Comment","f.object"=>"User",
  "@origin"=>"Origin","mod_mail_message"=>"ModMailMessage","new_message"=>"Message","@new_user"=>"User","@reset_user"=>"User"}
keys=sites.filter_map { _1.last[/errors_for[ (]([^ )]+)/,1] }.uniq
raise keys.inspect unless keys.sort==models.keys.sort
types=keys.map { "::"+models.fetch(_1) }.uniq.sort.join(" | ")
node=defs.fetch(320)[:node]
raise unless node.body.body.one? && Prism::ForwardingSuperNode===node.body.body.first
defaults=node.parameters.optionals.map { _1.value.slice }
raise unless defaults==%w[nil nil true true]
buf="::ActiveSupport::SafeBuffer"
opts="{ href: ::String, rev: ::Symbol, rel: ::String } | nil"
plans=[
 [291,[types],:errors,leaf.call(buf)],
 [320,["::String | ::Symbol | nil",opts,"bool","bool"],:tag,
  fork.call(leaf.call("::ActionView::Helpers::TagHelper::TagBuilder"),leaf.call(buf))],
 [339,["::User | nil"],:cabinet,{put:{rhs:leaf.call("nil")}}]
].map do |id,args,dep,t|
  r=defs.fetch(id)
  raise unless r[:signature].map(&:first)==[id==320 ? "opt" : "req"]*args.size
  {id:id,args:args,deps:[:dispatch,dep],tree:t,body:r[:body]}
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
  args=p[:args].map { p[:id]==320 ? "?(#{_1})" : _1 }
  text << "module #{owner}\n  def #{name}: (#{args.join(", ")}) #{p[:id]==339 ? "{ () -> void } " : ""}-> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/helper.json",JSON.pretty_generate({sites:sites,defaults:defaults,plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
