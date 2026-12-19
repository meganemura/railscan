require_relative "forward_catalog"
s,ledger,out=ARGV
api=JSON.parse(pin(ledger,"23ec65087daa92bb35bff50f9250eb3b5d0fb0ae0e2839376639c334cea4f616"))
deps=api.select{|x|x["key"].to_s.start_with?("::controller:ActionController::Flash#")}
raise unless deps.size==30
Dir.mkdir(out)
FileUtils.cp_r("#{s}/cache/sig",out)
File.write("#{out}/sig/_views.rbs",pin("#{s}/cuts/4.rbs","bd1ffb41f5ea9e2555de7f20b887184389fe1b3c763ed74b30bdc4041dc8a2fd"))
loss=[]
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  lines=File.readlines(path)
  n=loss.size
  RBS::Parser.parse_signature(lines.join).last.grep(RBS::AST::Declarations::Interface).each do |d|
    d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      dep=deps.find{|x|x["iface"]==d.name.to_s && x["method"]==m.name.to_s}
      next unless dep
      deps.delete(dep)
      idx=m.location.start_line-1
      raise unless branches(m)==[dep.fetch("provider")] && lines[idx]=="  def #{m.name}: #{dep["provider"]}\n"
      lines[idx]="  def #{m.name}: #{dep.fetch("original")}\n"
      loss << [d.name.to_s,m.name.to_s]
    end
  end
  File.write(path,lines.join) if n!=loss.size
end
raise unless deps.empty? && loss.uniq.size==30
b,keys=builder(out)
refs=JSON.load_file("#{s}/joint/refs.json")
refs.each do |r|
  m=b.build_instance(keys.fetch(r["view"])).methods.fetch(r["name"].to_sym)
  t=%w[alert notice].include?(r["name"]) ? "untyped" : r["result"]
  raise unless m.defined_in.to_s==r["view"] && m.method_types.map{|x|x.type.return_type.to_s}==[t]
end
env=b.env
names=env.interface_decls.keys.to_h{|k|[k.to_s,k]}
loss.each do |k,n|
  m=b.build_interface(names.fetch(k)).methods.fetch(n.to_sym)
  raise unless m.method_types.map{|x|x.type.return_type.to_s}==["untyped"]
end
File.write("#{out}/loss.json",JSON.generate(loss))
FileUtils.cp("#{s}/cache/certificate.json",out)
p [loss.size,refs.size]
