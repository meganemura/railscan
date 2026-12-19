require "json"
require "digest"
require "open3"
source,file = ARGV
raise unless Digest::SHA256.file(source).hexdigest=="8b0780a8fa8b97d6b3cb0b090d0a89f7fa1b92f07b847799200b3440965594a7"
rows = JSON.load_file(source)["result"].select{|r|r["group"]=="one_visible"}
hosts = rows.flat_map{|r|r["contexts"].map(&:first)}.uniq.sort
providers = rows.map{|r|r["provider"]}.uniq.sort
requests = rows.map do |r|
  pairs = r["contexts"].map{|c|[c.first,r["provider"]]}
  raise unless pairs.uniq==pairs && pairs.any?
  [r["key"],r["after"],pairs]
end
pool = requests.flat_map(&:last).uniq.sort
raise unless hosts.size==30 && providers.size==34 && pool.size==1020 && rows.size==483
File.write(file+".plan",JSON.generate({hosts:,providers:,pool:,requests:requests.map{|k,n,ps|[k,n,ps.map{|pair|pool.index(pair)}]}}))
# Synthetic comparisons only. Missing evidence is the archived state.
cut = pool.first
batches = [:absent,:complete,:cut].flat_map do |kind|
  requests.map do |_,_,pairs|
    {hosts:pairs.map{|h,_|hosts.index(h)},expected:1,rows:pairs.filter_map do |h,p|
      next if kind==:absent || (kind==:cut && [h,p]==cut)
      {host:hosts.index(h),effective:1,publicLookup:true}
    end}
  end
end
File.write(file,JSON.generate(batches))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/HostEvidence.lean",file)
raise log unless ok.success?
results = JSON.parse(log.lines.last)
raise unless results.size==batches.size
results.each_slice(rows.size).with_index do |mask,i|
  expected = requests.map{|_,_,pairs|i==1 || (i==2 && !pairs.include?(cut))}
  raise unless mask==expected
  p [i,mask.count(true),requests.zip(mask).sum{|(_,n,_),keep|keep ? n : 0}]
end
p cut
