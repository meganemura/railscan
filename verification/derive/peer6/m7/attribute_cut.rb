require_relative "forward_catalog"
source,out=ARGV
root="#{source}/history"
expected,read=JSON.parse(pin("#{source}/audit/attributes.json","25ddc50dc25405dc3043e46879740d77f1f8242f80d710373b2aa8be7b41695c"))
raise unless expected==read && expected.size==349
db,raw,hist=%w[db raw history].map{|k|JSON.parse(File.read("#{root}/#{k}.json"))}
# Stress three independent withdrawals. This scope does not clear callers
# elsewhere in the base; do not consume the partial result as production RBS.
cuts={}
db.each do |r|
  reason=case r["codec"]
  when "date" then "unknown clock conversion"
  else "unknown role mapping" if r["adapter"]=="enumOrdinal"
  end
  next unless reason
  cuts[r["owner"]+"#"+r["name"]]=reason
end
(raw+hist).each do |r|
  next if r["hold"]
  reason=cuts[r["owner"]+"#"+r["db"]]
  reason="non-JSON writes" if hist.include?(r)
  cuts[r["owner"]+"#"+r["name"]]=reason if reason
end
raise unless cuts.values.tally=={"unknown clock conversion"=>104,"unknown role mapping"=>2,"non-JSON writes"=>20}
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
b,n=builder(out)
edits=Hash.new{|h,k|h[k]=[]}
expected.each do |e|
  key,origin=JSON.parse(e.fetch("key"))
  next unless cuts[key]
  owner,name=key.split("#")
  m=b.build_instance(n.fetch(owner)).methods.fetch(name.to_sym)
  raise key unless origin==m.defined_in.to_s && m.method_types.map(&:to_s)==e["branches"] && !e["branches"].first.include?("untyped")
  loc=m.defs.first.member.location
  edits[loc.buffer.name.to_s]<<[loc.start_pos,loc.end_pos,"def #{name}: () -> untyped"]
  e["branches"]=["() -> untyped"]
end
raise unless edits.values.sum(&:length)==cuts.size
edits.each do |path,xs|
  src=File.read(path)
  xs.sort.reverse_each{|a,z,t|src[a...z]=t}
  File.write(path,src)
end
b,n=builder(out)
decoded=expected.map do |e|
  key=JSON.parse(e["key"]).first
  owner,name=key.split("#")
  m=b.build_instance(n.fetch(owner)).methods.fetch(name.to_sym)
  {key:[key,m.defined_in.to_s].to_json,visibility:m.accessibility.to_s,branches:m.method_types.map(&:to_s)}
end
File.write("#{out}/cuts.json",JSON.generate(cuts))
file="#{out}/result.json"
File.write(file,JSON.generate([expected,decoded]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/Whole.lean",file)
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)
p [cuts.size,decoded.count{|r|r[:branches]!=["() -> untyped"]}]
