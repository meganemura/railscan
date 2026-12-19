require_relative "forward_catalog"
base,bounds,out = ARGV
traces = JSON.parse(pin("#{base}/traces.json","f32f65b971119cc09529c61dc3be09cca8278a50e5278679536822418aeea5de"))
exits = JSON.parse(pin("#{base}/exits.json","0f2699407511a83840d28c7923c5a1ca5e7d6833dbde7d8a745350ab1acdb9a0"))
cases = JSON.parse(pin(bounds,"4d0351cba27a89fc2b433a18cf73d85a38feb2e9812204ae06f894a39cea8a95"))
rows = traces.zip(exits,cases).map do |ops,(_,_,names,_),c|
  raise unless ops.count("leave")==names.size && names.size==c["bounds"].size
  contracts = names.zip(c["bounds"]).filter_map do |name,ts|
    {key:name,tags:ts} unless %w[nil local unknown].include?(name)
  end.uniq
  raise unless contracts.map{|v|v[:key]}.uniq.size==contracts.size
  {ops:,table:contracts,allowed:c["allowed"]}
end
bypass = rows.map do |r|
  ops = r[:ops].dup
  ops.insert(ops.index("leave"),"marker")
  r.merge(ops:)
end
samples = rows+bypass+rows.map{|r|r.merge(table:[])}+rows.map{|r|r.merge(ops:["leave"]+r[:ops])}
File.write(out,JSON.generate(samples))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/ExitFlow.lean",out)
raise log[0,400] unless ok.success?
flags = JSON.parse(log.lines.last)
p flags.each_slice(34).map{|mask|mask.count(true)}
raise unless flags==exits.map{|r|(r[2]&%w[unknown local]).empty?}+[false]*102
