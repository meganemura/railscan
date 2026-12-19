require_relative "forward_catalog"
final,joined,frames,core,out=ARGV
audit=JSON.parse(pin("#{final}/partition.json","d07d96313ef40635d707b6cc7d0194046c8fce12ea45ad320e508c756eb03973")).first
targets=JSON.parse(pin("#{joined}/targets.json","7e7aab341eb807c7809ac48ea43d755fd26504f58c6cad2d6d09f3f7c753e359"))
before,after=JSON.parse(pin("#{joined}/joined.json","b2d20ced4f4ad651fa7b6117ca3d34f267d97c0e8ce758161f195ce06f45d217"))
struct=JSON.parse(pin(frames,"f71ef4539372be072600124c5966fdf56f6ef1a763d65a2e310a95484c78a993")).fetch(2)
raise unless struct["fields"]==["terms"]
group=lambda{|xs|xs.group_by{|x|JSON.parse(x["key"]).first}}
original=group.call(before)
current=group.call(after)
bindings=targets.map do |site,ks|
  xs=original.fetch(site,[])
  ys=current.fetch(site,[])
  [xs,ys].each{|set|raise unless set.map{|e|JSON.parse(e["key"])[1,3]}==ks}
  raise unless ks.any? || JSON.parse(site)==["test/helpers/searches_helper_test.rb",822,"new",921]
  {site:site,expected:xs,finalEntries:ys,anonymous:ks.empty? ? struct : nil}
end
raise unless bindings.flat_map{|b|b[:expected]}==before && bindings.flat_map{|b|b[:finalEntries]}==after
r={audit:audit,bindings:bindings}
mutate=lambda do |i,change|
  xs=bindings.dup
  xs[i]=xs.fetch(i).merge(change)
  r.merge(bindings:xs)
end
multi=bindings.index{|b|b[:expected].size==3}
anon=bindings.index{|b|b[:anonymous]}
first=bindings.first[:finalEntries].first
bad=[r.merge(bindings:bindings.drop(1)),mutate.call(multi,{finalEntries:bindings[multi][:finalEntries].drop(1)}),
     mutate.call(anon,{anonymous:nil}),mutate.call(anon,{anonymous:struct.merge("readers"=>[])}),
     mutate.call(0,{finalEntries:[first.merge("branches"=>first["branches"].reverse)]}),
     mutate.call(0,{finalEntries:[first.merge("visibility"=>"private")]}),
     mutate.call(0,{finalEntries:[first.merge("key"=>"changed")]})]
Dir.mkdir(out)
file="#{out}/joint.json"
File.write(file,JSON.generate([r]+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>core},"lean","--run","#{__dir__}/JointReplay.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*bad.size
p [bindings.size,current.size,after.size,after.sum{|e|e["branches"].size},bad.size]
