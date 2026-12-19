require_relative "forward_catalog"
libs,base,out=ARGV
shape={"kw"=>"(**bot)",nil=>"()"}.fetch(ARGV[3])
delta=JSON.parse(pin("#{out}/delta.json" ,shape=="()" ? "b318a8524a01c303bc63dbd41a2b83a9cdf1778ba370c7d033df51a57d24600c" : "a53902aa34f774e44eab135004c26215275f86e6a0d771afe3d673881180f037"))
def load_methods(libs,root,owners)
  loader=RBS::EnvironmentLoader.new
  File.readlines(libs,chomp:true).each{|lib|loader.add(library:lib)}
  loader.add(path:Pathname(root+"/sig"))
  env=RBS::Environment.from_loader(loader).resolve_type_names
  b=RBS::DefinitionBuilder.new(env:env)
  names=(env.class_decls.keys+env.interface_decls.keys).to_h{|k|[k.to_s,k]}
  owners.flat_map do |owner|
    k=names.fetch(owner)
    d=k.interface? ? b.build_interface(k) : b.build_instance(k)
    d.methods.map do |name,m|
      [[owner,name.to_s],[m.defined_in.to_s,m.accessibility.to_s,m.method_types.map(&:to_s)]]
    end
  end.to_h
end
owners=delta.map{|x|x["owner"]}.uniq
owners |= %w[::Leaf ::Page ::Picture ::Section]
a,b=[base,out].map{|root|load_methods(libs,root,owners)}
raise unless a.keys.sort==b.keys.sort
diff=a.keys.select{|k|a[k]!=b[k]}
p [owners.size,a.size,diff.size]
direct=delta.map{|r|r.values_at("owner","name")}
raise unless (direct-diff).empty?
p (diff-direct).map{|k|[k,a[k].first]}
delta.each do |r|
  key=r.fetch_values("owner","name")
  raise key.inspect unless a[key]==[key.first,"public",[r.fetch("before")]] && b[key]==[key.first,"public",[r.fetch("after")]]
end
diff.each do |k|
  from,access,ty=a.fetch(k)
  raise k.inspect unless direct.include?([from,k.last]) && access=="public" && ty.one? && ty.first.start_with?("(*bot, **bot)")
  raise unless b.fetch(k)==[from,access,[ty.first.sub("(*bot, **bot)",shape)]]
end
def pack(sig)
  [sig.first,sig.drop(1)]
end
File.write("#{out}/arity_read.json",JSON.generate(diff.sort.map{|k|[k,[pack(a[k]),pack(b[k])]]}))
