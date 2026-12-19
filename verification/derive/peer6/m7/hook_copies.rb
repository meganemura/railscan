require_relative "forward_catalog"
views,root,libs=ARGV
scenarios=JSON.load_file("#{views}/masks.json")
mapping={"::Account::Joinable#false#reset_join_code"=>"Account","::Leaf::Editable#false#edit"=>"Leaf"}
scenarios.each_with_index do |s,i|
  arm="#{root}/#{i}"
  checks=mapping.map do |key,host|
    name=key.split("#").last.to_sym
    path="#{arm}/sig/#{host.downcase}.rbs"
    text=File.read(path)
    record="::#{host}::_Record"
    decl=RBS::Parser.parse_signature(text).last.find{|x|x.name.to_s==record}
    ms=decl.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.name==name}
    raise unless ms.one? && ms.first.overloads.one?
    loc=ms.first.overloads.first.method_type.type.return_type.location
    raise unless loc.source=="true?"
    result=s["live"].include?(key) ? "true?" : "untyped"
    text[loc.start_pos...loc.end_pos]=result
    File.write(path,text)
    [record,name,result]
  end
  l=RBS::EnvironmentLoader.new
  File.readlines(libs,chomp:true).each{|lib|l.add(library:lib)}
  l.add(path:Pathname("#{arm}/sig"))
  env=RBS::Environment.from_loader(l).resolve_type_names
  b=RBS::DefinitionBuilder.new(env:env)
  checks.each do |record,name,result|
    k=env.interface_decls.keys.find{|n|n.to_s==record}
    m=b.build_interface(k).methods.fetch(name)
    raise unless m.method_types.map{|t|t.type.return_type.to_s}==[result]
  end
  p [i,checks.map(&:last)]
end
