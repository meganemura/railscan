require "digest"
require "json"
require "open3"
source,out,graph,sources=ARGV
raise unless Digest::SHA256.file(source).hexdigest==(sources ? "1ad1d9515f76ea00d97a00e5f1bc4ad8ec1e84cc428c07505c83a555d2121def" : "ff3f241d9a1327d4943f1ab43866321e331a844f12cb8debae5143c3311597ae")
require File.expand_path(source)
Dir.mkdir(out)
tests=[]
def encode(rows)
  heads=rows.map{|r|r.fetch("head")}
  raise unless !heads.empty? && heads.uniq==heads && heads.all?{|s|s.is_a?(String) && !s.empty?}
  raise unless rows.all?{|r|r.fetch("needs").is_a?(Array) && (r["needs"]-heads).empty?}
  rows.to_h{|r|[r["head"],{id:r["head"],needs:r["needs"]}]}
end
def replay(old,live)
  pos=old.keys.each_with_index.to_h
  rules=old.map do |key,r|
    {head:pos.fetch(key),needs:r.fetch(:needs).map{|s|pos.fetch(s)},current:live[key]==r}
  end
  got=EvidenceOrder.replay(old,live)
  seen=[]
  got.fetch(:trace).each do |r|
    id=pos.fetch(r.fetch(:head))
    raise if seen.include?(id) || rules[id][:needs]!=r.fetch(:needs).map{|s|pos.fetch(s)}
    seen<<id
  end
  raise unless got[:held]==old.keys-seen.map{|i|old.keys[i]}
  {rules:rules,trace:seen}
end
if sources
  raise unless Digest::SHA256.file(graph).hexdigest=="83f5a59c0580e41cb9cbb61e64da82b2e2bf9efed06de10b3ee5ad10dbaa27f3"
elsif graph
  raise unless %w[7e69f62f2e2b97cacfaa34d52644f1b3bf07af6576ce26a71f9e7efffb25866c 0672b1ed97dbb58f5abc53272411a2713542ef1cd9fcb7954156952eb5d7417f].include?(Digest::SHA256.file(graph).hexdigest)
end
rows=graph ? JSON.parse(File.read(graph)) : JSON.parse('[{"head":"c","needs":["b"]},{"head":"b","needs":["a"]},{"head":"a","needs":[]},{"head":"other","needs":[]}]')
old=encode(rows)
tests << replay(old,old)
raise unless tests.first[:trace].size==old.size
raise if graph && tests.first[:trace]!=(0...old.size).to_a
old.each_key do |k|
  live=old.reject{|key,_|key==k}
  tests << replay(old,live)
end
p [rows.size,rows.count{|r|!r["needs"].empty?},tests.drop(1).map{|t|old.size-t[:trace].size}.tally]
cycle=encode([{"head"=>"x","needs"=>["y"]},{"head"=>"y","needs"=>["x"]}])
tests<<replay(cycle,cycle)
positive=tests.size
tests << tests.last.merge(trace:[0,1])
tests << tests.first.merge(trace:tests.first[:trace].drop(1))
tests << tests[1].merge(trace:tests.first[:trace])
file="#{out}/order.json"
File.write(file,JSON.generate(tests))
log,pass=Open3.capture2e("lean","--run",File.join(__dir__,"Saturation.lean"),file)
raise log unless pass.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*positive+[false]*3
puts "#{positive} checked, 3 invalid traces rejected"
if sources
  raise unless Digest::SHA256.file(sources).hexdigest=="6b4a78408670a142357ee505dc029c11aef7d9318662592c2fccef4063cc15bd"
  ids=JSON.parse(File.read(sources))
  raise unless ids.size==112 && ids.uniq==ids
  # Anonymous source ids, not the producer's real boot or epoch.
  base={boot:"opaque",sources:ids}
  good=tests.first[:trace]
  snapshots=[[base,good],[base.merge(sources:ids.reverse),good]]
  ids.each_index do |j|
    current=base.merge(sources:ids.take(j)+ids.drop(j+1))
    snapshots<<[current,[]]<<[current,good]
  end
  batch="#{out}/manifest.json"
  File.write(batch,JSON.generate({old:base,rules:tests.first[:rules],snapshots:snapshots}))
  log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Manifest.lean"),batch)
  expected=[[true,true]]*2+[[false,true],[false,false]]*ids.size
  raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==expected
  p expected.tally
end
