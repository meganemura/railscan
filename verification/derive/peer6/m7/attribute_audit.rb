require_relative "forward_catalog"
base,root,out=ARGV
def rows(root,name,sha)
  JSON.parse(pin("#{root}/#{name}.json",sha))
end
db=rows(root,"db","8791ed5df3cd53559c077899ca7062a1b46e383d135b3eb5824b7958a9d00c87")
raw=rows(root,"raw","b7fa90b1ecc8e31def0eac0755dc312572045057079b02420d15f1c510b1b75d")
history=rows(root,"history","1934f877311f10826582aeea04cfdaecdbd312bf9d4abc5c0e4dcc4dcff6de0d")
by={}
(db+raw+history).each do |r|
  key=r.fetch("owner")+"#"+r.fetch("name")
  raise key if by[key] && !by[key]["hold"]
  by[key]=r
end
raise unless by.size==349 && by.values.count{|r|r["hold"]}==10
b,n=builder(root)
expected=[]
decoded=[]
reverse=Hash.new{|h,k|h[k]=[]}
by.each do |key,r|
  owner,name=r.values_at("owner","name")
  origin=r.fetch("origin",[owner]).first
  m=b.build_instance(n.fetch(owner)).methods.fetch(name.to_sym)
  raise key unless m.defs.one?
  member=m.defs.first.member
  loc=member.location
  sig="() -> "+r.fetch("result","untyped")
  raise key unless branches(member)==[sig]
  expected<<{key:[key,origin].to_json,visibility:"public",branches:[sig]}
  decoded<<{key:[key,m.defined_in.to_s].to_json,visibility:m.accessibility.to_s,branches:m.method_types.map(&:to_s)}
  if r["result"]
    path=Pathname(loc.buffer.name).realpath.relative_path_from(Pathname(root+"/sig").realpath).to_s
    reverse[path]<<[loc.start_pos,loc.end_pos,"def #{name}: () -> untyped"]
  end
end
files=->(d){Dir.glob("**/*.rbs",base:d+"/sig").sort}
raise unless files.call(base)==files.call(root)
files.call(root).each do |path|
  s=File.read("#{root}/sig/#{path}")
  reverse[path].sort.reverse_each{|a,z,t|s[a...z]=t}
  raise path unless s==File.read("#{base}/sig/#{path}")
end
Dir.mkdir(out)
def verify(out,label,expected,actual)
  file="#{out}/#{label}.json"
  File.write(file,JSON.generate([expected,actual]))
  log,ok=Open3.capture2e("lean","--run","#{__dir__}/Whole.lean",file)
  raise log unless ok.success? && !log.include?("sorryAx")
  JSON.parse(log.lines.last)
end
raise unless verify(out,"attributes",expected,decoded)
bad=decoded.map{|e|e[:key].include?("role_before_type_cast") ? e.merge(branches:["() -> ::Integer?"]) : e}
raise if verify(out,"lostSymbol",expected,bad)
p [files.call(root).size,by.size,reverse.values.sum(&:size)]
