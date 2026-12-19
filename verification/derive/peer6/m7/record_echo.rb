require_relative "forward_catalog"
require_relative "method_layout"
app,facts,base,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
decoded=JSON.parse(pin("#{base}/decoded.json","1b4f85dcf35cebe6a648ad16e14bb2b886a110f97737cf03b4eaff884b7c9813"))
models=f["models"].to_h{|m|[m["name"],m]}
spaces=f["namespaces"].to_h{|n|[n["name"],n]}
idx=catalog(base)
b,n=builder(base)
Dir.mkdir(out)
FileUtils.cp_r("#{base}/.",out)
rows=[]
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  RBS::Parser.parse_signature(File.read(path)).last.grep(RBS::AST::Declarations::Interface).each do |d|
    iface=d.name.to_s
    next unless iface.end_with?("::_Record")
    owner=iface.delete_suffix("::_Record")
    model=owner.delete_prefix("::")
    origins=models.fetch(model).dig("unsaved","defined") || {}
    space=spaces[model]
    d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      name=m.name.to_s
      row={path:path.delete_prefix(out+"/"),owner:,iface:,name:,before:slots(m),original:branches(m)}
      rows<<row
      loc=origins[name]
      next unless space && loc && m.overloads.one? && row[:original].first.end_with?(" -> untyped")
      file="#{app}/#{loc["path"]}"
      next unless File.file?(file)
      ast=Prism.parse_file(file)
      next unless ast.success?
      mod=ast.value.statements.body.grep(Prism::ModuleNode).select do |decl|
        decl.body&.body&.grep(Prism::DefNode)&.any?{|x|!x.receiver && x.name==m.name && x.location.start_line==loc["line"]}
      end
      next unless mod.one?
      provider=mod.first.constant_path.slice
      next unless space["includes"].include?(provider)
      key="::#{provider}##{name}"
      src=idx[key]&.fetch(1)
      next unless src && compatible(src,m)
      deps=decoded.select{|r|r["key"].take(3)==["::"+provider,"false",name]}
      next if deps.empty?
      candidates=space["includes"].select{|p|idx.key?("::#{p}##{name}")}
      origin=b.build_instance(n.fetch("::"+provider)).methods.fetch(m.name)
      target=b.build_instance(n.fetch(owner)).methods.fetch(m.name)
      next unless bound(origin,"::"+provider) && bound(target,iface) && target.method_types.map(&:to_s)==branches(m)
      next unless origin.method_types.map(&:to_s)==branches(src)
      pos=m.overloads.first.method_type.location
      row.merge!(key:,deps:deps.map{|r|r["line"]},loc:,sha:Digest::SHA256.file(file).hexdigest,
        provider:branches(src).first,unique:candidates==[provider],active:[true],shape:true,
        start:pos.start_pos,stop:pos.end_pos)
    end
  end
end
links=rows.select{|r|r[:key]}
p [rows.size,links.size,links.count{|x|x[:unique]}]
p links.map{|r|r[:key]}.take(12)
file="#{out}/record_rules.json"
File.write(file,JSON.generate(links.map{|r|r.merge(original:r[:original].first)}))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ViewProjection.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
answers=JSON.parse(log.lines.last)
raise unless answers.size==links.size
links.zip(answers).group_by{|r,t|r[:path]}.each do |path,xs|
  bytes=File.read("#{out}/#{path}")
  xs.sort_by{|r,t|r[:start]}.reverse_each do |r,t|
    bytes[r[:start]...r[:stop]]=t
    r[:expected]=[t]
  end
  File.write("#{out}/#{path}",bytes)
end
bb,nn=builder(out)
interfaces=bb.env.interface_decls.keys.to_h{|k|[k.to_s,k]}
read=[]
expected=[]
rows.each do |r|
  iface=r[:iface]
  name=r[:name].to_sym
  m=bb.build_interface(interfaces.fetch(iface)).methods.fetch(name)
  desired=r.fetch(:expected,r[:original])
  raise name.to_s unless bound(m,iface) && branches(m.defs.first.member)==desired
  r[:after]=slots(m.defs.first.member)
  key=[iface,name].to_json
  expected<<{key:,visibility:"public",branches:desired}
  read<<{key:,visibility:m.accessibility,branches:m.method_types.map(&:to_s)}
  next unless r[:expected]
  effective=bb.build_instance(nn.fetch(r[:owner])).methods.fetch(name)
  raise name.to_s unless bound(effective,iface) && effective.method_types.map(&:to_s)==desired
end
file="#{out}/record_check.json"
File.write(file,JSON.generate([expected,read]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/Whole.lean",file)
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)
File.write("#{out}/records.json",JSON.generate(rows))
p [rows.sum{|r|r[:before].size},*[:before,:after].map{|k|rows.sum{|r|r[k].values.count(true)}}]
