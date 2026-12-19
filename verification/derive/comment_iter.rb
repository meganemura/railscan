require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="228ba92bfb8dbd24b71cc2761c0fbbcdb868a3c6579c6e3ae92bfbae7031e3b2"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="ff631b8f965956ca522326dd0ec092193cdf8b29f3442386f79166bec8039faa"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
laws={
 dispatch:"pinned Comment and hydrator targets; standard nil, comparison and String operators",
 scope:"Comment.none, recursive scope and from preserve relation, User or nil input",
 collection:"array or ordinary relation of Comments or nil, relation.each delegates to records, no foreign inserts",
 index:"integer subscript, size and offset; hydrate preserves Comment or nil",
 yield:"required block with ordinary completion, no break, throw or nonlocal return",
 stories:"merged stories are Array of Story"
}
plans=[]
add=lambda do |id,args,deps,tree,block=nil|
  r=defs.fetch(id)
  raise unless r[:signature].map(&:first)==(id==554 ? %w[req req] : ["req"]*args.size)
  raise unless !block || r[:node].slice.include?("yield")
  plans << {id:id,args:args,deps:[:dispatch]+deps,tree:tree,body:r[:body],block:block}
end
add.call(486,[],[],leaf.call("nil"))
add.call(508,[],[],fork.call(leaf.call("bool"),leaf.call("bool")))
add.call(512,[],[],fork.call(leaf.call(s),fork.call(leaf.call(s),leaf.call(s))))
add.call(513,[],[],leaf.call("bool"))
rel="::ActiveRecord::Relation"
add.call(543,["::User?"],[:scope],fork.call(leaf.call(rel),leaf.call(rel)))
ary="::Array[::Comment?]"
add.call(554,["#{ary} | #{rel}","::User?"],[:collection],leaf.call("void"))
deps=[:collection,:index]
[558,569].each { add.call(_1,["::Integer"],deps,leaf.call("::Comment?")) }
blk="{ (::Comment?) -> void }"
add.call(559,[],deps+[:yield],leaf.call(ary),blk)
add.call(570,[],deps+[:yield],leaf.call("::Integer"),blk)
add.call(561,["::Array[::Story]"],deps+[:yield,:stories],leaf.call("nil"),
  "{ (::Story, ::CommentVoteHydrator::StoryThreadWindow) -> void }")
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
    next if t=="void"
    idx=slot[:index]
    raise if a[idx].last
    a[idx][1]=t
  end
  text << "class #{owner}\n  #{p[:id]==554 ? "private " : ""}def #{side=="singleton" ? "self." : ""}#{name}: (#{p[:args].join(", ")}) #{p[:block] ? p[:block]+" " : ""}-> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/iter.json",JSON.pretty_generate({plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
