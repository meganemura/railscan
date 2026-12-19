require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="413c7da31e4ded31f54f82ca603b77e9ac60999c06d05d6586252ebf7653e340"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="5a3e043169608186a1c852a68bbfcbaff4e2f18c78900c6753386fd3413d690e"
raise unless Bridge133.sha("#{root}/db/schema.rb")=="4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
rows=Bridge133.inventory(root)
a=JSON.parse(File.read("#{prior}/actual.json"))
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
s="::String"
c="::Comment"
u="::User"
laws={
  "dispatch"=>"ordinary pinned definitions, compatible callers, no extra normal exits",
  "comment"=>"Comment final conditional enqueue, slot 511",
  "story"=>"ModNotification.notice_story result at 776",
  "votes"=>"ordinary user and story/comment receivers, scalar reason, unchanged or counters disabled returns nil",
  "mail"=>"deliver_now via unhalted default callbacks returns the delivered message; no exception handler yielding alternate value",
  "titles"=>"persisted title string, integer counts, sort_by produces pairs, bare break",
  "tags"=>"ordinary string tags, transaction returns save! true or nil on rollback, no other block break",
  "html"=>"nonstreaming render of partial or binary data returns String, redirect default Integer status, scalar request",
  "avatar"=>"prior 1068 and guarded present bytes"
}
raise unless (cut-laws.keys).empty?
base={511=>["::HotspotIndexJob","false","nil"],776=>["::Array[::ModNotification]","nil"]}
raise unless a[511].last==base[511].join(" | ") && a[776].last=="::Array[::ModNotification]?"
[476,478,481].each do |i|
  raise unless a[i].last=="::Mail::Message"
  base[i]=[a[i].last]
end
raise unless a[1068].last=="::String | nil"
calls=[]
rows.each do |r|
  walk=lambda do |n|
    if Prism::CallNode===n && n.receiver&.slice=="Vote" && n.name==:on
      pairs=n.arguments.arguments.fetch(0).elements
      kw=pairs.to_h { [_1.key.unescaped,_1.value.slice] }
      raise unless kw.size==pairs.size && (kw.keys-%w[vote user story comment reason update_counters]).empty?
      raise unless kw.key?("user") && %w[-1 0 1].include?(kw.fetch("vote")) && (kw.key?("story") ^ kw.key?("comment"))
      calls << [r[:path],n.location.start_offset,kw]
    end
    n.compact_child_nodes.each { walk.call(_1) }
  end
  walk.call(r[:node])
end
raise unless calls.size==7
spec={
  529=>[[],[],[511],"comment"],
  911=>[[],[],[776],"story"],
  1141=>[["::Integer",u,"::Story | nil","::Comment | nil","::String | nil","bool"],["nil"],[511,911],"votes"],
  667=>[[],[],[476],"mail"],671=>[[],[],[478],"mail"],1076=>[[s],[],[481],"mail"],
  945=>[["::Array[::String]",u],["true","nil"],[],"tags"],
  948=>[[s,u],["::Array[[ ::String, ::Integer ]]","nil"],[],"titles"],
  22=>[[],[s],[],"avatar"],59=>[[c],[s],[],"html"],
  62=>[[c,"bool | ::String | nil"],[s,"::Integer"],[],"html"]
}
plans=spec.map do |id,(args,direct,targets,law)|
  deps=["dispatch",law]
  deps += %w[comment story] if id==1141
  deps << "html" if id==22
  {slot:id,args:args,direct:direct,targets:targets,deps:deps,body:defs.fetch(id)[:body]}
end
Dir.mkdir(out)
file="#{out}/forward.json"
active=plans.select { (_1[:deps]&cut).empty? }
File.write(file,JSON.generate([base.to_a,active.map { _1.slice(:slot,:direct,:targets) }]))
rule="#{__dir__}/ForwardExit.lean"
log,ok=Open3.capture2e("lean","--run",rule,file)
raise log unless ok.success?
results=JSON.parse(log.lines.last).to_h
text=File.read("#{prior}/candidate.rbs")
active.each do |p|
  id=p[:slot]
  r=defs.fetch(id)
  owner,side,name=r[:key]
  ret=results.fetch(id).join(" | ")
  p[:result]=ret
  raise unless r[:signature].size==p[:args].size
  params=r[:signature].zip(p[:args]).map do |(kind,k),t|
    {"req"=>"","opt"=>"?","keyreq"=>"#{k}: ","key"=>"?#{k}: "}.fetch(kind)+"(#{t})"
  end
  text << "class #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{params.join(", ")}) -> (#{ret})\nend\n"
  r[:slots].zip(p[:args]+[ret]).each do |slot,t|
    i=slot[:index]
    raise if a[i].last
    a[i][1]=t
  end
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/plans.json",JSON.pretty_generate({calls:calls,plans:plans,laws:laws,cut:cut,log:log,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
