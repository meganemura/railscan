require_relative "forward_catalog"
require_relative "view_snapshot"
facts,defs,macro,helpers,grid,out=ARGV
fs=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
entries=JSON.parse(pin(defs,"acc3f0bf4a702184f5a79c18e2851a72245674639afb292dfd0d2c19ef4ab327"))
events=JSON.parse(pin(macro,"5ce3e690906db0194b4db8799c4d22cf931b10cea83eba03f165211d69d18bef"))
pin(helpers,"b502f60df54660a6f2097dfe082483b439dec5673e54461f2d01b2fc5b7ccdc0")
plan=JSON.parse(pin(grid,"a94a0137b9f8c9b3e61008ac63e5de8982f02a21e9053be9a04a6e2227d3a6f1"))
origins={}
entries.each do |e|
  o=e["origin"]
  key=o.values_at("owner","name")
  raise if origins.key?(key)
  origins[key]=o.values_at("original","digest","line")
end
events.select{|e|e["kind"]=="helper_method"}.each do |e|
  dep=e["deps"].last
  raise unless dep["text"]==e["field"]
  e["field"].delete_prefix("helper_method :").split(", :").each do |name|
    key=[e["owner"].delete_prefix("::")+"::HelperMethods",name]
    raise if origins.key?(key)
    origins[key]=[name,dep["digest"],dep["line"]]
  end
end
keys=ViewSnapshot.candidates(fs)
prediction=keys.map{|h,o,m|[h,o,m,"match",*origins.fetch([o,m])]}
raise unless prediction.size==1148
File.write(out,JSON.generate(prediction))
p [keys,prediction].map{|x|Digest::SHA256.hexdigest(JSON.generate(x))}
p prediction.group_by{|h,o,*|o.end_with?("::HelperMethods") ? "forward" : plan["hosts"].include?("::"+h) ? "pool" : h}.transform_values(&:size)
