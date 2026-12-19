require_relative "forward_catalog"
root,gen,toggle,caller,out=ARGV
loader=RBS::EnvironmentLoader.new
%w[logger forwardable tempfile erb json net-http timeout uri socket openssl].each{|lib|loader.add(library:lib)}
loader.add(path:Pathname(root+"/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
b=RBS::DefinitionBuilder.new(env:env)
classes=env.class_decls.keys.to_h{|k|[k.to_s,k]}
interfaces=env.interface_decls.keys.to_h{|k|[k.to_s,k]}
records=JSON.parse(pin("#{gen}/ledger.json","5fe4dc26d88ed21677d11e8d2b8a13ead1f91a5c32651780304178a8b5bb4972")).fetch("records")
cases=JSON.parse(pin("#{gen}/status.json","3a50369ac0d43a0c2b17d30f3c1a500b677b8e1b03fff541fcef1e9c514d6e73"))
pairs=records.values.zip(cases)
toggles=JSON.parse(pin("#{toggle}/toggle.json","e140b91294a815a4d800be5ca0bbb8fe129960dd0d15c46074c76a40ecd9c3b3")).fetch("original")
pairs+=toggles.keys.map{|k|{"origin"=>k,"owner"=>k,"name"=>"toggle!"}}.zip(JSON.load_file("#{toggle}/status.json"))
evidence={}
pairs.each do |r,c|
  owner,origin,name=r.fetch_values("owner","origin","name")
  d=interfaces[owner] ? b.build_interface(interfaces.fetch(owner)) : b.build_instance(classes.fetch(owner))
  m=d.methods.fetch(name.to_sym)
  raise [owner,origin,name,m.defined_in.to_s].inspect unless m.defined_in.to_s==origin
  results=m.method_types.map{|t|t.type.return_type.to_s}
  key=owner+"#"+name
  raise [key,results,c["returns"]].inspect unless c.fetch("returns")==results && !evidence.key?(key)
  raise key if name=="toggle!" && c["deps"].first!=key
  evidence[key]=c.merge("returns"=>results)
end
sites=JSON.parse(pin("#{caller}/sites.json","a7eea6ed8eda8e02c0dec206fdb784e42e57d9e5ce7d0dd81a198f4406de083c"))
cs=JSON.parse(pin("#{caller}/cases.json","37785fd561c231f018fd5c3632236134e5476d36256909064a53c95be97503a9"))
uses=sites.values.zip(cs).map do |site,p|
  key,ctx=site.last(2)
  raise key unless evidence.fetch(key)==p.fetch("source") && p.fetch("ctx")==ctx
  {"index"=>evidence.keys.index(key),"target"=>key,"ctx"=>ctx,"result"=>p.fetch("result")}
end
File.write(out,JSON.generate({keys:evidence.keys,rows:evidence.values,uses:}))
p [evidence.size,evidence.values.sum{|c|c["returns"].size},uses.size]
