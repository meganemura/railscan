require_relative "forward_catalog"
base,open_root,out=ARGV
rows=JSON.parse(pin("#{base}/view.json","fd2f2c18ee6383037befe8cbf0d7b834af1d9b32b1b6e64d2bfad011878a0571"))
writers=JSON.parse(pin("#{open_root}/view.json","23ec65087daa92bb35bff50f9250eb3b5d0fb0ae0e2839376639c334cea4f616"))
names=%w[allowed_attributes allowed_tags]
rows.concat(writers.select{|r|names.map{|k|k+"="}.include?(r["method"])})
by=rows.to_h{|r|[r["iface"],r["method"]].then{|key|[key,r]}}
domain="(::Set[::String] | ::Array[::String])"
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
targets=[]
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  s=File.read(path)
  edits=[]
  RBS::Parser.parse_signature(s).last.grep(RBS::AST::Declarations::Interface).each do |d|
    next unless d.name.to_s.end_with?("::_View")
    d.members.each do |m|
      key=[d.name.to_s,m.name.to_s]
      name=key.last
      next unless names.include?(name.delete_suffix("=").delete_prefix("sanitizer_"))
      r=by.fetch(key)
      current=branches(m).first
      target=if name.end_with?("=")
        raise unless current==r.fetch("original")
        "[T < #{domain}?] (T val) ?{ (?) -> untyped } -> T"
      else
        raise unless current==r.fetch("provider")
        current.sub(/ -> [^>]+\z/," -> "+domain+(name.start_with?("sanitizer_") ? "" : "?"))
      end
      r.merge!("provider"=>target,"requires"=>"all writers and aliases preserve nil or Array/Set of String; ordinary defaults and dispatch")
      loc=m.overloads.first.method_type.location
      edits<<[loc.start_pos,loc.end_pos,target]
      targets<<key
    end
  end
  edits.sort.reverse_each{|a,z,t|s[a...z]=t}
  File.write(path,s) unless edits.empty?
end
raise unless targets.uniq.size==96
b,_=builder(out)
interfaces=b.env.interface_decls.keys.to_h{|k|[k.to_s,k]}
targets.each do |iface,name|
  m=b.build_interface(interfaces.fetch(iface)).methods.fetch(name.to_sym)
  raise name unless bound(m,iface) && m.method_types.map(&:to_s)==[by.fetch([iface,name])["provider"]]
  next unless name.end_with?("=")
  mt=m.method_types.first
  raise name unless mt.type_params.first.upper_bound_type.to_s==domain+"?" &&
    [mt.type.return_type,mt.type.required_positionals.first.type].all?{|x|RBS::Types::Variable===x && x.name==:T}
end
FileUtils.cp("#{__dir__}/SharedWriter.lean",out)
Dir.chdir(out) do
  abort unless system("lean","-o","SharedWriter.olean","SharedWriter.lean")
  abort unless system({"LEAN_PATH"=>Dir.pwd},"lean","#{__dir__}/BoundedView.lean")
end
File.write("#{out}/view.json",JSON.generate(rows))
