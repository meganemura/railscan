require "json"
require "digest"
require "open3"
require "fileutils"
graph,virt,prior,out=ARGV
def pin(path,sha)
  raw=File.read(path)
  raise path unless Digest::SHA256.hexdigest(raw)==sha
  JSON.parse(raw)
end
ledger=pin("#{virt}/ledger.json","e9fc669d90a4a6d89f228e6428fecbca2ba0fb1617f0d50f9cabf596a40ecff4")
impact=pin("#{graph}/impact.json","f820ab9097efc3c6c60cc8d67a537746ccd2b04e94a50bee47eca922ef1cedd8")
ids=ledger.fetch("rules").fetch("422").last
rows=JSON.parse(File.read("#{virt}/decoded.json"))
base=rows.fetch(420)
definition=lambda{|r|k=r.fetch("key");JSON.generate([ledger["treehash"],k,ledger["defs"].fetch(k.first),r["type"]])}
targets=ids.map do |id|
  r=rows.fetch(id-2)
  raise unless r["type"]==impact.fetch("rules").fetch(id.to_s)["type"]
  [definition.call(r),id]
end
fixed={baseId:definition.call(base),targets:targets}
tests=impact.fetch("atomic").map{|_,lost|{observed:fixed,available:ids-lost}}
mutants=[fixed.merge(baseId:"changed"),fixed.merge(targets:targets.drop(1)),
  fixed.merge(targets:targets+[["new",ids.first]]),fixed.merge(targets:[["changed",ids.first]]+targets.drop(1))]
tests+=mutants.map{|snap|{observed:snap,available:ids}}
Dir.mkdir(out)
file="#{out}/cases.json"
File.write(file,JSON.generate([fixed,tests]))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"FamilyCut.lean"),file)
raise log[0,500] unless ok.success? && !log.include?("sorryAx")
checks=JSON.parse(log.lines.last)
raise unless checks==impact["impact"].map{|_,lost|(ids&lost).empty?}+[false]*4
p checks.tally
# Restore the prior projection for a changed lookup only, without claiming
# it represents the additional losses of a source-premise withdrawal.
raise unless checks.last==false
before=pin("#{prior}/decoded.json","46c3189681e0b20623ca62996d6558c543fa12edc5eab9e6c0338ac95077bba3")
raise unless rows.each_index.select{|i|rows[i]!=before[i]}==[420]
pin("#{prior}/certificate.json","17cd7a5c9f8a0195467a0c991b3dac9d3c8c0d9a7b7d61b9275cb732ae143a1b")
FileUtils.cp_r("#{prior}/sig",out)
%w[decoded.json certificate.json].each{|name|FileUtils.cp("#{prior}/#{name}",out)}
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:{422=>["untyped","invalidate changed lookup"]}}))
