require_relative "forward_catalog"
libs,root=ARGV
d=JSON.load_file("#{root}/counters.json")
loader=RBS::EnvironmentLoader.new
File.readlines(libs,chomp:true).each{|lib|loader.add(library:lib)}
loader.add(path:Pathname(root+"/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
build=RBS::DefinitionBuilder.new(env:env)
interfaces=env.interface_decls.keys.to_h{|k|[k.to_s,k]}
classes=env.class_decls.keys.to_h{|k|[k.to_s,k]}
def read(m)
  raise unless m.accessibility==:public && m.method_types.size==2
  [m.defined_in.to_s,m.method_types.map(&:to_s)]
end
d["links"].each do |x|
  m=build.build_instance(classes.fetch(x["host"])).methods.fetch(x["name"].to_sym)
  x["provider"],x["actual"]=read(m)
end
d["rows"].each do |x|
  k=x["owner"]
  b=interfaces.key?(k) ? build.build_interface(interfaces[k]) : build.build_instance(classes.fetch(k))
  provider,x["after"]=read(b.methods.fetch(x["name"].to_sym))
  raise x.inspect unless provider==k && x["after"].last==x["before"]
end
p d["links"].group_by{|x|x["actual"]}.transform_values(&:size)
File.write("#{root}/checked.json",JSON.generate(d))
