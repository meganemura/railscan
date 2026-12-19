require_relative "forward_catalog"
require_relative "project_methods"
facts,src,domain_file,base,out,lock_file=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
domain=JSON.parse(pin(domain_file,"0605313e40a23482af736a4ec592b87ef1314b2060a060936b0446f8041ca93c"))
require File.expand_path("#{src}/bodies")
def one(xs)
  raise xs.size.to_s unless xs.one?
  xs.first
end
paths={"Callbacks"=>"lib/active_record/callbacks.rb","Persistence"=>"lib/active_record/persistence.rb"}
layers={"increment!"=>"Callbacks","decrement!"=>"Persistence"}
bodies=(layers.to_a+[["increment!","Persistence"]]).map do |name,layer|
  key="ActiveRecord::#{layer}##{name}@0"
  file=paths.fetch(layer)
  defs=Sigfactory::Bodies.of(File.read("#{src}/activerecord/#{file}"))
  b=one(f["bodies"].select{|x|x["key"]==key})
  digest=one(defs.select{|x|x.key==key}).digest
  raise unless b.values_at("state","path","gem","digest")==["active",file,"activerecord",digest]
  {name:,layer:,digest:}
end
models=f["models"].map{|m|"::"+m["name"]}
links=models.product(layers.keys).map do |host,name|
  layer=layers.fetch(name)
  x=one(f["typed_methods"].select{|m|"::"+m["owner"]==host && m["name"]==name})
  raise unless x.fetch_values("state","gem","path","defined_as","ahead","parameters")==
    ["defined","activerecord",paths.fetch(layer),"def",[],[["req","attribute"],["opt","by"],["key","touch"]]]
  {host:,name:,layer:,ahead:x["ahead"]}
end
rows=project_methods(base,out,models,domain,layers.keys,["::ActiveRecord::Locking::Optimistic"]+paths.keys.map{|n|"::ActiveRecord::"+n}) do |before|
  "(::Symbol | ::String, ?::Integer) -> self\n    | "+before
end
p [links.size,rows.size,rows.sum{|x|x[:hosts].size}]
lock=Digest::SHA256.hexdigest(pin(lock_file,"a5c41c6b5fa8b7ddff26b13dcf97bd2c77c9404bcd33c4229668477bde212712"))
File.write("#{out}/counters.json",JSON.generate({lock:,bodies:,links:,rows:}))
