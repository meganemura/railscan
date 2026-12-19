require "json"
require "digest"
require "open3"
hold,entry,out=ARGV
def pin(path,sha)
  raw=File.read(path)
  raise unless Digest::SHA256.hexdigest(raw)==sha
  JSON.parse(raw)
end
sha=File.basename(hold)=="hold2" ? "33052659050845290b5ddc14e63951d9da0df675489321afa43d362f9991f5e7" : "42abf27af1459dc02d439ce30908824a457235a8c4b3a4f3b5444f24dff5735e"
rules,cases=pin("#{hold}/cases.json",sha)
stores=pin("#{entry}/stores.json","eb0618eafc60671bd23aa61d2811f0cf4e3796d1d8d8908aaf96b904895df9fe")
groups=rules.select{|r|r["stage"]=="edited-group"}
links=stores["rules"].map do |id,c|
  deps=[id.to_i]+c["requires"].grep(/^slot:/).map{|s|Integer(s.delete_prefix("slot:"))}
  gs=deps.flat_map do |i|
    hits=groups.select{|r|r["needs"].include?(i)}
    raise unless hits.one? || (i==651 && hits.empty?)
    hits.map{|r|r["head"]}
  end
  {slot:id.to_i,groups:gs,cert:c}
end
live=links.flat_map{|l|l[:cert]["requires"]}.uniq
Dir.mkdir(out)
filtered=rules.reject{|r|cases.first["dropIds"].include?(r["head"])}
[0,1].each do |i|
  file="#{out}/check#{i}.json"
  File.write(file,JSON.generate([filtered,[cases[i]["kept"],[live,links]]]))
  log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"GuardedEntry.lean"),file)
  raise log[0,400] unless ok.success? && !log.include?("sorryAx")
  ids=links.zip(JSON.parse(log.lines.last)).filter_map{|l,b|l[:slot] if b}.sort
  p ids
  raise unless ids==(i.zero? ? [123,160,162,164,468] : [])
end
