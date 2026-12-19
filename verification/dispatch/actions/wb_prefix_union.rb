require "json"
require "digest"
def snapshot(path)
  doc=JSON.parse(File.read(path))
  groups=Hash.new{|h,k|h[k]=[]}
  doc.fetch("files").each do |file|
    next unless file["kind"]=="ruby"
    raise unless file["status"]=="typed"
    file.fetch("calls").each do |r|
      groups[[file.fetch("path"),*r.values_at("start","end","method_name")]]<<r.values_at("kind","receiver_type","method_decls","return_type")
    end
  end
  [groups,doc["failed"]]
end
out,*paths=ARGV
raise unless paths.size==8
proofs=paths.each_slice(4).map do |base,left,right,union|
  snapshots=[base,left,right,union].map{|p|snapshot(p)}
  raise unless snapshots.map(&:last).uniq.size==1
  tables=snapshots.map(&:first)
  raise unless tables.map{|t|t.keys.sort_by(&:to_s)}.uniq.one?
  rows=tables.first.keys.filter_map do |key|
    b,l,r,u=tables.map{|t|t.fetch(key)}
    next if [l,r,u].all?{|x|x==b}
    raise key.inspect unless [b,l,r,u].all?(&:one?) && (l==b)!=(r==b) && u==(l==b ? r : l)
    kind,receiver,decls,type=u.first
    raise key.inspect unless kind=="typed" && receiver && !decls.to_a.empty? && type
    raise key.inspect unless b.first.last=="untyped"
    [key,type=="untyped" ? "lookup_only" : (l==b ? "prefix" : "contracts"),decls,type]
  end
  raise unless rows.map{|r|r[1]}.tally=={"contracts"=>74,"prefix"=>14,"lookup_only"=>2}
  rows.sort_by(&:to_s)
end
raise unless proofs.first==proofs.last
File.write(out,JSON.generate({rows:proofs.first,inputs:paths.map{|p|Digest::SHA256.file(p).hexdigest},verified:false,rename:false}))
puts proofs.first.size
