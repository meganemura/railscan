require "json"
require "digest"
boot,audit,left,right,out=ARGV
ledger=JSON.parse(File.read(audit))
raise unless Digest::SHA256.file(boot).hexdigest==ledger.fetch("inputs").first
ns=JSON.parse(File.read(boot)).fetch("namespaces").group_by{|n|"::"+n.fetch("name")}
def groups(path)
  index=Hash.new{|h,k|h[k]=[]}
  JSON.parse(File.read(path)).fetch("files").each do |f|
    next unless f.fetch("kind")=="ruby"
    raise unless f.fetch("status")=="typed"
    f.fetch("calls").each do |c|
      key=[f.fetch("path"),*%w[start end method_name].map{|k|c.fetch(k)}]
      index[key]<<c.slice("kind","method_decls","return_type","receiver_type")
    end
  end
  index
end
a,b=groups(left),groups(right)
keys=(a.keys|b.keys).group_by(&:last)
rows=ledger.fetch("rows").filter_map do |r|
  next unless %w[included_result anonymous_typed].include?(r["reason"])
  owner,s,name=r.fetch("key")
  raise unless s=="false" && r.fetch("owners").one? && ns.fetch(owner).one?
  target=r["owners"].first+"#"+name
  n=ns[owner].first
  methods=n.fetch("defined_methods").select{|m|!m.fetch("singleton") && m["name"]==name}
  raise unless methods.one?
  sites=keys.fetch(name,[]).map do |k|
    pair=[a[k],b[k]]
    status=if !pair.all?(&:one?)
      "unpaired"
    elsif !pair.all?{|xs|xs.first["method_decls"]==[target]}
      "other_or_unknown"
    elsif !pair.all?{|xs|xs.first["kind"]=="typed"}
      "not_typed"
    elsif pair.first.first["return_type"]!=pair.last.first["return_type"]
      "different_returns"
    else
      "same_declaration"
    end
    {span:k,status:status,pair:pair}
  end
  {slot:r,target:target,definition:methods.first,prepends:n.fetch("prepends"),sites:sites}
end
p rows.size
p rows.flat_map{|r|r[:sites].map{|s|s[:status]}}.tally
p rows.select{|r|r[:sites].none?{|s|s[:status]=="same_declaration"}}.map{|r|r[:target]}
File.write(out,JSON.pretty_generate({pins:[boot,audit,left,right].map{|f|Digest::SHA256.file(f).hexdigest},
  rows:rows,complete:false,rename:false,missing:%w[runtime_receiver_closure lookup_prefix generation_stability]}))
