require_relative "mint_replay"
require "open3"
fw,base,held,dml,out=ARGV
plans=JSON.parse(pin("#{fw}/ledger.json","cd9cb10e996c66b85dc652e39892f891d692d1b6244c16464a1fe61dcc6a9c1a"))["plans"]
_,stats=JSON.parse(pin("#{fw}/counts.json","e1fa6d8b6ce14f5a38ba2e112314a08f02327d4dd20aa209a67c1599e60da84f"))
rows=JSON.parse(pin("#{base}/decoded.json","45442b25d8cb85ba5c7f76bc2a077d1599d4414e8036325a360566c3083461c7"))
hold=JSON.parse(pin("#{held}/hold.json","6175d728e8c1a1aff12ff887d392716f04f482cef017e3830e93fcb21796f988"))
counts=JSON.parse(pin("#{dml}/ledger.json","b1c000698e5aabeb0a6467ca4c466da622a3286f57bcdf7667d34656bc138f50"))
raise unless hold.map{|r|r["key"]}==rows.map{|r|r["key"]}
ids=hold.select{|r|["owner body not established","depends on held owner","group held"].include?(r["reason"])}.map{|r|r["line"]}
raise unless ids.size==54
cuts=counts["cuts"].map{|c|c.join("+")}.zip(counts["loss"]).to_h
cuts["concern"]=ids
cuts["both"]=ids|counts["loss"].last
certs=JSON.parse(File.read("#{fw}/forward.json")).take(plans.size)
plans.values.zip(certs).each do |(key,needs),c|
  raise unless c.values_at("target","needs","active")==[key,needs,needs]
end
Dir.mkdir(out)
file="#{out}/cut.json"
File.write(file,JSON.generate(cuts.values.flat_map{|drop|certs.map{|c|c.merge("active"=>c["active"]-drop)}}))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"ScopedForward.lean"),file)
raise unless ok.success? && !log.include?("sorryAx")
answers=JSON.parse(log.lines.last).each_slice(plans.size).to_a
loss=cuts.zip(answers).to_h do |(label,drop),xs|
  removed=plans.keys.zip(xs).reject(&:last).map(&:first)
  raise unless removed==plans.select{|_,(_,needs)|!(needs&drop).empty?}.keys
  p [label,removed.size,removed.sum{|k|stats.fetch(k).values.count(true)}]
  [label,removed]
end
File.write("#{out}/loss.json",JSON.pretty_generate(loss))
