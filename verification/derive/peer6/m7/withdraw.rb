require_relative "mint_replay"
require_relative "overlay"
require "fileutils"
require "open3"
prior,full,out=ARGV
ledger=JSON.parse(pin("#{full}/ledger.json","9fca047dca23e56bc2211219719e878987b39cae04dc09645bc01a0cf8a2e68b"))
trace=JSON.parse(pin("#{full}/trace.json","b17273de6b09a5271d24540a9ef36ca936b857a0b7f4db687a751566e8b57260"))
initial=pin("#{prior}/decoded.json","834cea6e9ed96a2c9f160aa89df4beab7bb3c9acaf1373dae99b4cf526024e0c")
cert=pin("#{prior}/certificate.json","2901780250d5ffad7a3f61750db1dcda1e86b8718b571a9df8bdeda12a3d5b31")
rules=ledger.fetch("rules").transform_keys(&:to_i)
ids=ledger.fetch("premises").keys.map(&:to_i)
cases=(0..ids.size).flat_map{|n|ids.combination(n).to_a}.map do |drop|
  kept=ledger.fetch("facts").keys.map(&:to_i)+(ids-drop)
  rules.each{|i,(_, *needs)|kept<<i if (needs-kept).empty?}
  {dropIds:drop,kept:kept}
end
Dir.mkdir(out)
path="#{out}/cuts.json"
stale=cases.drop(1).map{|c|c.merge(kept:cases.first[:kept])}
File.write(path,JSON.generate([trace.fetch("rules"),cases+stale]))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Withdraw.lean"),path)
raise log unless ok.success? && !log.include?("sorryAx") &&
  JSON.parse(log.lines.last)==[true]*32+[false]*31
# Frozen upstream arm. Surviving slots only describe this overlay.
cases.group_by{|c|rules.keys & c[:kept]}.each_with_index do |(alive,group),j|
  dir="#{out}/arm#{j}"
  Dir.mkdir(dir)
  rows=JSON.parse(initial)
  e,d=JSON.parse(cert)
  apply_overlay(prior,dir,rows,e,d,rules.slice(*alive))
  raise unless rows.zip(JSON.parse(initial)).filter_map{|a,b|a["line"] if a!=b}==alive.sort
  log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Whole.lean"),"#{dir}/certificate.json")
  raise log unless ok.success? && JSON.parse(log.lines.last)==true && !log.include?("sorryAx")
  File.write("#{dir}/cuts.json",JSON.generate(group))
  p [j,alive,group.size]
end
