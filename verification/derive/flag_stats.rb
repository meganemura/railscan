require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="0dafb4b1e2d231617428416bcc3e9f7482228ff7678c1968fb3f2f1097fb0cd1"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="b55094944556c436260723498e4fb1315ffffb16afcbe2c26694af1e3dc02c8f"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
laws={
 dispatch:"stable pinned targets, no other entry or writes",
 inputs:"ordinary scalar interval params or absent, showing_user User, interval record param String",
 clock:"valid interval units produce Duration, ago on current zoned or system Time",
 cache:"noncolliding Rails.cache keys, same shape on hit as on miss, symbol keys preserved",
 sql:"ordinary SQLite numeric aggregates, nullable empty set and zero divisor, aliases as selected",
 model:"persisted users, integer ids, username String or nil"
}
sites=[]
Dir.glob("#{root}/app/**/*.{rb,erb}").sort.each do |file|
  File.readlines(file).each_with_index do |line,i|
    next unless line.include?("FlaggedCommenters.new")
    src=line[/FlaggedCommenters\.new\([^)]*\)/] or raise
    call=Prism.parse(src).value.statements.body.first
    args=call.arguments.arguments.map(&:slice)
    raise unless ['"90d"',"'1m'",'params[:period]','interval[:param]','@interval[:param]'].include?(args.first)
    raise unless args.drop(1).empty? || args.drop(1)==["1.day"]
    sites << [file.delete_prefix(root+"/"),i+1,args]
  end
end
raise unless sites.size==5 && defs.fetch(602)[:node].parameters.optionals.first.value.slice=="30.minutes"
interval="{ param: ::String, dur: ::Integer, intv: ::String, human: ::String, placeholder: bool }"
input=sites.any? { _1.last.first=="params[:period]" } ? "::String | nil" : "::String"
duration="::ActiveSupport::Duration"
number="::Integer | ::Float | nil"
agg="{ stddev: #{number}, sum: ::Integer | nil, avg: ::Float | nil, n_comments: ::Float | nil, n_commenters: ::Integer }"
row="{ username: ::String | nil, rank: ::Integer, sigma: #{number}, n_comments: ::Integer, n_stories: ::Integer, n_flags: ::Integer, average_flags: #{number}, stddev: ::Integer, percent_flagged: #{number} }"
table="::Hash[::Integer, #{row}]"
plans=[]
add=lambda do |id,args,deps,tree|
  r=defs.fetch(id)
  raise unless r[:signature].map(&:first)==(id==602 ? %w[req opt] : ["req"]*args.size)
  plans << {id:id,args:args,deps:[:dispatch,:inputs]+deps,tree:tree,body:r[:body]}
end
add.call(348,[input],[],fork.call(leaf.call(interval),leaf.call(interval)))
add.call(346,[interval],[:clock],leaf.call("::Time","::ActiveSupport::TimeWithZone"))
add.call(602,[input,duration],[:clock],leaf.call("void"))
stats=[:clock,:sql,:cache]
memo=->(ty) { {memo:{old:leaf.call(ty),rhs:leaf.call(ty)}} }
add.call(605,[],stats,memo.call(agg))
[606,607].each { add.call(_1,[],stats,leaf.call("::Float")) }
add.call(608,[],stats+[:model],memo.call(table))
add.call(604,["::User"],stats+[:model],leaf.call(row,"nil"))
add.call(131,[],stats+[:model],{put:{rhs:leaf.call(table)}})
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
  args=p[:args].dup
  args[1]="?"+args[1] if p[:id]==602
  text << "#{owner.end_with?("Helper") ? "module" : "class"} #{owner}\n  #{p[:id]==602 ? "private " : ""}def #{side=="singleton" ? "self." : ""}#{name}: (#{args.join(", ")}) -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/stats.json",JSON.pretty_generate({sites:sites,plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
