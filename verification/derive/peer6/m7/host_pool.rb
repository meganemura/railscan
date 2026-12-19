require "digest"
require "json"
require "open3"
path,source,out = ARGV
raise unless Digest::SHA256.file(path).hexdigest=="a94a0137b9f8c9b3e61008ac63e5de8982f02a21e9053be9a04a6e2227d3a6f1"
plan = JSON.load_file(path)
hosts,providers,pairs,requests = plan.values_at("hosts","providers","pool","requests")
pool = pairs.map do |h,p|
  {methodId:providers.index(p),row:{host:hosts.index(h),publicLookup:true,effective:1}}
end
raise unless Digest::SHA256.file(source).hexdigest=="8b0780a8fa8b97d6b3cb0b090d0a89f7fa1b92f07b847799200b3440965594a7"
expected = JSON.load_file(source)["result"].select{|r|r["group"]=="one_visible"}
raise unless requests.map(&:first)==expected.map{|r|r["key"]}
qs = requests.zip(expected).map do |(_,_,refs),r|
  {methodId:providers.index(r["provider"]),hosts:r["contexts"].map{|c|hosts.index(c.first)},refs:}

end
# Substitute a genuine success from another method on the same host.
swapped = qs.map do |q|
  first = q[:refs].first
  foreign = pool.index{|e|e[:row]==pool[first][:row] && e[:methodId]!=q[:methodId]}
  raise unless foreign
  q.merge(refs:[foreign]+q[:refs].drop(1))
end
outside = qs.map{|q|q.merge(refs:q[:refs]+[pool.size])}
File.write(out,JSON.generate([pool,qs+swapped+outside]))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/HostPool.lean",out)
raise log[0,300] unless ok.success?
flags = JSON.parse(log.lines.last)
raise unless flags==[true]*483+[false]*966
p flags.each_slice(483).map{|xs|xs.count(true)}
