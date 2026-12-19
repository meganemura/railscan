require_relative "mint_replay"
require "open3"
dir,arm,file=ARGV
pin("#{dir}/internal_premises.rb","ad8a9f0953ad570b7d74258e02926e1e5004969597b989870dd1d8ce102614a2")
pin("#{dir}/evidence_order.rb","1ad1d9515f76ea00d97a00e5f1bc4ad8ec1e84cc428c07505c83a555d2121def")
require File.expand_path("internal_premises",dir)
rows=JSON.parse(pin("#{arm}/decoded.json","16a299a7cd287d1ba56bb60a7131c698cf0bc6e1bb910c9a992d942a91832d44"))
expected,actual=JSON.parse(pin("#{arm}/certificate.json","df032af3937f7b106769c2b4e6e03c057100a84bdf83f6e37a108c3782037bab"))
raise unless expected==actual
epoch={"boot"=>"17166329134","sources"=>{}}
ids={}
evidence=[113,728,149,110].to_h do |i|
  row=rows.fetch(i-2)
  path=row.fetch("path")
  bytes=File.binread("#{arm}/sig/#{path}")
  epoch["sources"][path]=Digest::SHA256.hexdigest(bytes)
  owner,k,name,_=row.fetch("key")
  decl=RBS::Parser.parse_signature(bytes).last.fetch(0)
  methods=decl.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.name.to_s==name && m.kind==:instance}
  raise unless decl.name.to_s==owner && k=="false" && methods.one? && methods.first.overloads.one?
  after=methods.first.overloads.first.method_type.to_s
  raise unless actual.any?{|r|JSON.parse(r["key"])==[path,owner,k,name] && r["branches"]==[after]}
  key=[owner.delete_prefix("::"),"instance",name]
  ids[key]=i
  [i,{"key"=>key,"after"=>after,"origin"=>{"slot"=>i},"boot"=>epoch["boot"]}]
end
refs=[113,149,728].map do |i|
  e=evidence.fetch(i)
  {"declared"=>"::"+e["key"].first,"name"=>e["key"].last,
   "result"=>RBS::Parser.parse_method_type(e["after"]).type.return_type.to_s}
end
evidence[110]["origin"]["observation"]={"sites"=>[{"receiver"=>refs}]}
pub=epoch.merge("evidence"=>evidence.values_at(113,728,110))
hidden=evidence.fetch(149)
build=lambda{|extra|InternalPremises.graph(pub,epoch.merge("evidence"=>extra))}
base,visible=build.call([hidden])
raise unless base.fetch(evidence[110]["key"])[:needs].map{|k|ids.fetch(k)}==[113,149,728]
encode=lambda{|g|g.map{|k,r|{head:ids.fetch(k),stamp:r[:id],needs:r[:needs].map{|x|ids.fetch(x)}}}}
tests=[]
[[hidden],[],[hidden.merge("origin"=>{"changed"=>true})]].each_with_index do |extra,j|
  now,_=build.call(extra)
  replay=InternalPremises.replay(base,now,visible)
  xs=replay[:trace].map{|r|ids.fetch(base.key(base.values.find{|v|v[:id]==r[:head]}))}
  output=xs & visible.map{|k|ids.fetch(k)}
  raise unless output.sort==(j.zero? ? [110,113,728] : [113,728])
  good={now:encode.call(now),xs:xs,output:output}
  tests<<good<<good.merge(output:output+[149])<<good.merge(output:j.zero? ? [113,728] : [113,728,110])
end
begin
  build.call([hidden.merge("after"=>"() -> ::Oauth::AccessToken")])
  raise "unexpected acceptance"
rescue RuntimeError=>e
  raise unless e.message.start_with?("stale declaration")
end
File.write(file,JSON.pretty_generate({base:encode.call(base),visible:visible.map{|k|ids.fetch(k)},tests:tests}))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Hidden.lean"),file)
puts log
raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true,false,false]*3
