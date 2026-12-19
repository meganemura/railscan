require_relative "forward_catalog"
env_root,root=ARGV
bundle=JSON.load_file("#{root}/origins.json")
a,b=JSON.parse(pin("#{root}/effective/effective.json","66003507dd0c1ec051fb532cdccafbd1848bd7b658e3cf94c06266a9b2bb7628"))
raise unless a==b && bundle["sources"].size==a.size
bundle["sources"].zip(a).each do |s,r|
  raise unless [s["types"],s["access"]]==r.fetch_values("branches","visibility")
  key,owner=JSON.parse(r["key"])
  raise unless owner==s["provider"] && JSON.parse(key)==s.fetch_values("file","owner","side","name")
end
loader=RBS::EnvironmentLoader.new
File.readlines("#{env_root}/libs",chomp:true).each{|lib|loader.add(library:lib)}
loader.add(path:Pathname(root+"/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
build=RBS::DefinitionBuilder.new(env:env)
names=env.interface_decls.keys.to_h{|k|[k.to_s,k]}
classes=env.class_decls.keys.to_h{|k|[k.to_s,k]}
def read(root)
  files=Dir.glob("#{root}/sig/**/*.rbs").sort
  out={}
  files.each do |path|
    RBS::Parser.parse_signature(File.read(path)).last.grep(RBS::AST::Declarations::Interface).each do |d|
      k=d.name.to_s
      next unless k.match?(/::_(Record|Shared)$/)
      d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        key=[k,m.name.to_s]
        raise if out.key?(key)
        out[key]=[path.delete_prefix(root+"/sig/"),m]
      end
    end
  end
  out
end
base=env_root+"/cache"
orig=read(base)
now=read(root)
raise unless orig.keys==now.keys && now.keys==bundle["all"].map{|r|r.values_at("iface","name")}
delta=[]
def count(ms)
  ts=ms.values.flat_map{|_,m|m.overloads.map{|o|o.method_type.type.return_type}}
  [ts.size,ts.count{|t|t.is_a?(RBS::Types::Bases::Any)},ts.count{|t|t.is_a?(RBS::Types::Bases::Void)},ts.count{|t|t.is_a?(RBS::Types::Bases::Bottom)}]
end
p [count(orig),count(now)]
bundle["all"].each do |r|
  k,n=r.fetch_values("iface","name")
  path,m=now.fetch([k,n])
  file,prior=orig.fetch([k,n])
  raise unless path==file && file==r["file"] && branches(prior)==r["before"]
  effective=build.build_interface(names.fetch(k)).methods.fetch(n.to_sym)
  sig=effective.method_types.map(&:to_s)
  raise [k,n,sig,branches(m)].inspect unless effective.defined_in.to_s==k && effective.accessibility==:public && sig==branches(m)
  r["after"]=sig
  delta << [k,n] if sig!=r["before"]
  next unless %w[copy primary derive].include?(r["status"])
  r["hosts"].each do |h|
    target=build.build_instance(classes.fetch(h["host"])).methods.fetch(n.to_sym)
    h["actual"]=target.defined_in.to_s
    h["actualTypes"]=target.method_types.map(&:to_s)
    raise [k,n,h["actual"],h["actualTypes"],sig].inspect unless target.accessibility==:public && h["actualTypes"]==sig
  end
end
raise unless delta.size==2
p delta
File.write("#{root}/joined.json",JSON.generate(bundle))
