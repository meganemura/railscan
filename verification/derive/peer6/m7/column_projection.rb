require_relative "forward_catalog"
facts,src,base,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
domain=JSON.parse(pin("#{base}/domain.json","0605313e40a23482af736a4ec592b87ef1314b2060a060936b0446f8041ca93c"))
require File.expand_path("#{src}/bodies")
file="lib/active_record/persistence.rb"
defs=Sigfactory::Bodies.of(File.read("#{src}/activerecord/#{file}"))
shapes={"update_column"=>[["req","name"],["req","value"],["key","touch"]],
        "update_columns"=>[["req","attributes"]]}
def one(xs)
  raise xs.size.to_s unless xs.one?
  xs.first
end
digests=shapes.keys.to_h do |name|
  key="ActiveRecord::Persistence##{name}@0"
  b=one(f["bodies"].select{|x|x["key"]==key})
  digest=one(defs.select{|x|x.key==key}).digest
  raise unless b.values_at("state","path","gem","digest")==["active",file,"activerecord",digest]
  [name,digest]
end
models=f["models"].map{|m|"::"+m["name"]}
links=models.product(shapes.keys).map do |host,name|
  x=one(f["typed_methods"].select{|m|"::"+m["owner"]==host && m["name"]==name})
  raise unless x.fetch_values("state","gem","path","defined_as","ahead","parameters")==
    ["defined","activerecord",file,"def",[],shapes.fetch(name)]
  {host:,name:,digest:digests.fetch(name),ahead:x["ahead"]}
end
require_relative "project_methods"
rows=project_methods(base,out,models,domain,shapes.keys,["::ActiveRecord::Persistence"]) do |before|
  before.sub(/ -> untyped\z/," -> bool")
end
p [links.size,rows.size,rows.sum{|x|x[:hosts].size}]
File.write("#{out}/columns.json",JSON.generate({links:,rows:}))
