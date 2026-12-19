require_relative "forward_catalog"
libs,base,out=ARGV
def views(libs,root)
  loader=RBS::EnvironmentLoader.new
  File.readlines(libs,chomp:true).each{|lib|loader.add(library:lib)}
  loader.add(path:Pathname(root+"/sig"))
  env=RBS::Environment.from_loader(loader).resolve_type_names
  b=RBS::DefinitionBuilder.new(env:env)
  views=env.interface_decls.keys.select{|k|k.to_s.end_with?("::_View")}.map{|k|[k,b.build_interface(k)]}
  helper=env.class_decls.keys.find{|k|k.to_s=="::BooksHelper"}
  (views+[[helper,b.build_instance(helper)]]).flat_map do |k,d|
    d.methods.map do |name,m|
      [[k.to_s,name.to_s],[m.defined_in.to_s,m.accessibility.to_s,m.method_types.map(&:to_s)]]
    end
  end.to_h
end
domain=JSON.parse(pin("#{out}/domain.json","2c3cd628c3ea9c6768edcccf7841a3519069274608de8465fd788de2bd3c0545"))
a=views(libs,base)
b=views(libs,out)
raise unless a.keys.sort==b.keys.sort
diff=b.keys.select{|k|a[k]!=b[k]}.sort
p [a.size,diff.size]
raise unless diff==domain.map{|_,owner|[owner,"book_toc_tag"]}.sort
rows=diff.map do |k|
  owner,name=k
  origin,access,after=b.fetch(k)
  raise unless origin==owner && access=="public" && a.fetch(k).take(2)==[origin,access]
  {owner:,name:,origin:,before:a[k].last,after:}
end
File.write("#{out}/viewread.json",JSON.generate(rows))
