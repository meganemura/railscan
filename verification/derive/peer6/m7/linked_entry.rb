require "json"
require "open3"
require "digest"
graph,dir=ARGV
raw=File.read("#{graph}/cuts.json")
raise unless Digest::SHA256.hexdigest(raw)=="4e88f16d1071821d72ceabdaa3e35e2bdb7a64ec305c33e108061f55dbfe68c3"
rules,cases=JSON.parse(raw)
# Only the positive prefix validated by replay_cuts.rb. Input digests are
# specific to the previous projection; reuse only identical slot propositions.
traces=cases.take(496).map{|c|c.fetch("kept")}
raise unless Digest::SHA256.file("#{dir}/stores.json").hexdigest=="eb0618eafc60671bd23aa61d2811f0cf4e3796d1d8d8908aaf96b904895df9fe"
raw=File.read("#{ARGV.fetch(2)}/decoded.json")
raise unless Digest::SHA256.hexdigest(raw)=="46c3189681e0b20623ca62996d6558c543fa12edc5eab9e6c0338ac95077bba3"
rows=JSON.parse(raw)
slots=rules.select{|r|r["head"].between?(2,944)}
raise unless slots.size==678 && slots.all?{|r|rows.fetch(r["head"]-2)["type"]==r["type"]}
stores=JSON.parse(File.read("#{dir}/stores.json"))
targets=[160,162,164,176,178]
sources=[149,150,261]
groups=(targets+sources).to_h do |id|
  gs=rules.select{|r|r["stage"]=="edited-group" && r["needs"].include?(id)}
  raise unless gs.one?
  [id,gs.first.fetch("head")]
end
links=targets.map do |id|
  c=stores.fetch("rules").fetch(id.to_s)
  raise unless sources.all?{|i|c["requires"].include?("slot:#{i}")}
  {groups:groups.values_at(id,*sources),cert:c}
end
live=links.flat_map{|l|l[:cert]["requires"]}.uniq
file="#{dir}/linked.json"
File.write(file,JSON.generate([live,[links,traces]]))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"LinkedEntry.lean"),file)
raise log[0,500] unless ok.success? && !log.include?("sorryAx")
results=JSON.parse(log.lines.last)
raw=File.read("#{graph}/impact.json")
raise unless Digest::SHA256.hexdigest(raw)=="f820ab9097efc3c6c60cc8d67a537746ccd2b04e94a50bee47eca922ef1cedd8"
atomic=JSON.parse(raw).fetch("atomic")
local=atomic.map{|_,lost|targets.map{|id|!lost.include?(id)}}
raise unless results==atomic.map{|_,lost|targets.map{|id|(lost&[id,*sources]).empty?}}
p [results.size,local.flatten.count(false),results.flatten.count(false),local.zip(results).count{|l,r|l!=r}]
