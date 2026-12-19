require_relative "forward_catalog"
base,facts,out=ARGV
views=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("views")
decoded=JSON.parse(pin("#{base}/decoded.json","1b4f85dcf35cebe6a648ad16e14bb2b886a110f97737cf03b4eaff884b7c9813"))
providers=views.flat_map{|v|v["helpers"]}.uniq
entries=decoded.map{|x|x["key"]}.select{|o,s,m|s=="false" && providers.include?(o.delete_prefix("::"))}
keys=entries.map{|o,s,m|o+"#"+m}.uniq
c=catalog(base)
table=keys.group_by{|k|k.split("#").last}
b,n=builder(base)
require_relative "method_layout"
rows=[]
Dir.mkdir(out)
FileUtils.cp_r("#{base}/.",out)
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  RBS::Parser.parse_signature(File.read(path)).last.grep(RBS::AST::Declarations::Interface).each do |d|
    iface=d.name.to_s
    next unless iface.end_with?("::_View")
    parents=views.select{|v|v["helpers"].include?(iface.delete_prefix("::").delete_suffix("::_View"))}
    d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      candidates=table.fetch(m.name.to_s,[])
      next if candidates.empty?
      key=candidates.first
      owner=key.split("#").first
      src=c.fetch(key)[1]
      target=b.build_instance(n.fetch(owner)).methods.fetch(m.name)
      unique=candidates.one? && bound(target,owner) && target.method_types.map(&:to_s)==branches(src)
      active=parents.map{|v|v["helpers"].include?(owner.delete_prefix("::"))}
      loc=m.overloads.first.method_type.location
      raise unless m.overloads.one? && !m.overloading?
      rows<<{path:path.delete_prefix(out+"/"),iface:,method:m.name,parents:parents.map{|v|v["owner"]},
        key:,active:,unique:,shape:compatible(src,m),provider:branches(src).first,original:branches(m).first,
        start:loc.start_pos,stop:loc.end_pos,before:slots(m)}
    end
  end
end
file="#{out}/projection.json"
File.write(file,JSON.generate(rows))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ViewProjection.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
answers=JSON.parse(log.lines.last)
raise unless answers.size==rows.size
rows.zip(answers).group_by{|r,t|r[:path]}.each do |rel,edits|
  s=File.read("#{out}/#{rel}")
  edits.reverse_each do |r,t|
    next if r[:original]==t
    s[r[:start]...r[:stop]]=t
  end
  File.write("#{out}/#{rel}",s)
end
bb,_=builder(out)
interfaces=bb.env.interface_decls.keys.to_h{|k|[k.to_s,k]}
rows.zip(answers).each do |r,t|
  iface=r[:iface]
  m=bb.build_interface(interfaces.fetch(iface)).methods.fetch(r[:method])
  raise r[:key] unless bound(m,iface) && m.method_types.map(&:to_s)==[t]
  r[:after]=slots(m.defs.first.member)
  r[:changed]=r[:original]!=t
end
File.write("#{out}/view.json",JSON.generate(rows))
p [keys.size,rows.size,rows.count{|x|x[:changed]},rows.sum{|x|x[:before].size},
   *[:before,:after].map{|k|rows.sum{|x|x[k].values.count(true)}}]
