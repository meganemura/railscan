require_relative "forward_catalog"
libs,root,source,destination=ARGV
d=JSON.load_file(source || "#{root}/columns.json")
loader=RBS::EnvironmentLoader.new
File.readlines(libs,chomp:true).each{|lib|loader.add(library:lib)}
loader.add(path:Pathname(root+"/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
build=RBS::DefinitionBuilder.new(env:env)
interfaces=env.interface_decls.keys.to_h{|k|[k.to_s,k]}
classes=env.class_decls.keys.to_h{|k|[k.to_s,k]}
def read(m)
  raise unless m.accessibility==:public && m.method_types.one?
  t=m.method_types.first
  [m.defined_in.to_s,t.to_s]
end
d["links"].each do |x|
  m=build.build_instance(classes.fetch(x["host"])).methods.fetch(x["name"].to_sym)
  x["provider"],x["actual"]=read(m)
end
d["rows"].each do |x|
  k=x["owner"]
  b=interfaces.key?(k) ? build.build_interface(interfaces[k]) : build.build_instance(classes.fetch(k))
  provider,x["after"]=read(b.methods.fetch(x["name"].to_sym))
  raise unless provider==k && x["after"]==x["before"].sub(/ -> untyped\z/," -> bool")
end
p d["links"].group_by{|x|x["actual"]}.transform_values(&:size)
p d["links"].reject{|x|x["actual"].end_with?(" -> bool")}
File.write(destination || "#{root}/checked.json",JSON.generate(d))
