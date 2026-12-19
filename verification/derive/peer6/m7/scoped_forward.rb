require_relative "forward_catalog"
root,rails,out=ARGV
pin("#{rails}/relation/delegation.rb","ecac12083bc8c61ac3e66898a99f5f2c30c3cb3b06afd438a7611f7fea23b00b")
pin("#{rails}/relation.rb","28bc2816c78f17fe10d8854fb9772a57c378e1e90ddff64f7d1cf4aa1fa88abb")
rows=JSON.parse(pin("#{root}/decoded.json","45442b25d8cb85ba5c7f76bc2a077d1599d4414e8036325a360566c3083461c7"))
groups=rows.group_by{|r|o,s,n=r["key"];o+(s=="true" ? "." : "#")+n}
idx=catalog(root)
b,names=builder(root)
edits=Hash.new{|h,k|h[k]=[]}
plans={}
audit=idx.filter_map do |key,(path,m,l)|
  next unless l
  next [key,:external] unless groups[l] && idx[l]
  owner,name=key.split("#")
  model=owner.sub(/::ActiveRecord_(Relation|Associations_CollectionProxy)\z/,"")
  target=l.split(/[.#]/).first
  next [key,:owner] if model==owner || m.name!=idx[l][1].name || (l.include?(".") && target!=model)
  next [key,:pending] unless groups[l].all?{|r|%w[same fill corrected].include?(r["status"]) && !r["type"].include?("untyped")}
  next [key,:multiple] unless m.overloads.one?
  source=idx[l][1]
  next [key,:block] unless source.overloads.all?{|o|o.method_type.block==m.overloads.first.method_type.block}
  direct=b.build_singleton(names.fetch(model)).methods[name.to_sym]
  next [key,:dispatch] unless bound(direct,target) && direct.method_types.map(&:to_s)==branches(source)
  wrapped=b.build_instance(names.fetch(owner)).methods[name.to_sym]
  next [key,:shadow] unless bound(wrapped,owner) && wrapped.method_types.map(&:to_s)==branches(m)
  loc=m.overloads.first.method_type.location
  edits[path]<<[loc.start_pos,loc.end_pos,branches(source).join("\n    | ")]
  plans[key]=[l,groups[l].map{|r|r["line"]}]
  [key,:planned]
end
p audit.map(&:last).tally
raise unless audit.size==190 && !plans.empty?
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
%w[certificate.json decoded.json].each{|f|FileUtils.cp("#{root}/#{f}",out)}
edits.each do |path,changes|
  raw=File.read(path)
  changes.sort.reverse_each{|a,z,s|raw[a...z]=s}
  File.write(path.sub(root,out),raw)
end
after=catalog(out)
builder2,names2=builder(out)
certs=plans.map do |key,(target,needs)|
  owner,name=key.split("#")
  model=owner.sub(/::ActiveRecord_(Relation|Associations_CollectionProxy)\z/,"")
  direct=builder2.build_singleton(names2.fetch(model)).methods.fetch(name.to_sym)
  raise key unless bound(direct,target.split(/[.#]/).first) && direct.method_types.map(&:to_s)==branches(idx.fetch(target)[1])
  m=builder2.build_instance(names2.fetch(owner)).methods.fetch(name.to_sym)
  raise key unless bound(m,owner) && m.method_types.map(&:to_s)==branches(after.fetch(key)[1])
  {target:target,resolved:after.fetch(key)[2],expected:JSON.generate(branches(idx.fetch(target)[1])),
   decoded:JSON.generate(m.method_types.map(&:to_s)),active:needs,needs:needs}
end
bad=certs.flat_map do |c|
  [c.merge(resolved:"other"),c.merge(decoded:"[]")]+c[:needs].map{|i|c.merge(active:c[:needs]-[i])}
end
file="#{out}/forward.json"
File.write(file,JSON.generate(certs+bad))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"ScopedForward.lean"),file)
raise log[0,250] unless status.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*certs.size+[false]*bad.size
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:{},plans:plans,audit:audit,requires:[
  "active source contracts including inside scope, exact Rails model dispatch, argument and block forwarding",
  "scope entry preserves input, restore preserves result, no credit to source totals or rename"]}))
p [plans.size,plans.values.map(&:first).uniq.size,bad.size]

stats=[idx,after].map do |data|
  all=audit.to_h{|key,_|[key,slots(data.fetch(key)[1])]}
  p [all.values.sum(&:size),all.values.sum{|s|s.values.count(true)},
     all.values.map{|s|s.values.all? ? :full : s.values.any? ? :partial : :empty}.tally]
  all
end
stats.first.each do |k,bs|
  as=stats.last.fetch(k)
  raise k unless bs.keys.sort==as.keys.sort && bs.all?{|name,typed|!typed || as[name]}
end
File.write("#{out}/counts.json",JSON.generate(stats))
