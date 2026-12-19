require_relative "forward_catalog"
root = ARGV.fetch(0)
diff = JSON.parse(pin("#{root}/changes.json","66e13b0d3bec297b6838b0cf61d568aa43ea839a79a7c4c0b7d7acbf7cd6c8d8")).to_h{|k,n,a,b|[k,[n,a,b]]}
reads = 8.times.map do |i|
  data = JSON.load_file("#{root}/#{i}/audit/all.json").last
  ledger = JSON.load_file("#{root}/#{i}/audit/ledger.json")
  raise unless data.size==1501 && ledger.sum{|r|r["total"]}==3733 &&
    ledger.sum{|r|r["after"]}==2109+[60,15,30].each_with_index.sum{|n,k|i.anybits?(1<<k) ? n : 0}
  [[1,2,4].select{|n|i.anybits?(n)},data]
end
choices = reads.first.last.map do |e|
  record = diff.delete(JSON.parse(e["key"]).take(2))
  if record
    n,a,b = record
    raise unless e["branches"]==[a]
    {base:e,added:e.merge("branches"=>[b]),needs:[n]}
  else
    {base:e,added:e,needs:[]}
  end
end
raise unless diff.empty?
file = "#{root}/replay.json"
wrong = reads.map.with_index{|(live,_),i|[live,reads[i^7].last]}
File.write(file,JSON.generate([choices,reads+wrong]))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/ViewRevert.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*8+[false]*8
puts log
