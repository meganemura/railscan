require_relative "forward_catalog"
require "prism"
app,facts,root,partition,out=ARGV
models=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("models").to_h{|m|[m["name"],m]}
audit=JSON.parse(pin(partition,"d64464612c0a0f28a803ab1ed84fefabe995422d94f33524302cb9f7a5958df1")).first
path="app/models/leaf/editable.rb"
tree=Prism.parse(pin("#{app}/#{path}","f4a1589e01e4eca54021c987a2d6801139aa61159fa5b07fb79861c91aa3e371"))
raise unless tree.success?
pin("#{app}/app/models/leaf.rb","6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca")
pin("#{app}/app/models/edit.rb","82d26a0e4fb2ebe256a8bde52595c42e2f8ab4de46fc0a052c514a0e7bc252b0")
types=pin("#{app}/app/models/leafable.rb","68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903")[/TYPES = %w\[ (.*?) \]/,1].split.map{|t|"::"+t}
assoc=models.fetch("Leaf").fetch("associations").find{|a|a["name"]=="edits"}
raise unless assoc.values_at("macro","collection","held")==["has_many",true,false]
model="::"+assoc.fetch("model")
scopes=models.fetch(assoc.fetch("model")).fetch("scopes")
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
file="#{out}/sig/edit.rbs"
src=pin(file,"fc759c3b321e3f43745da2a46375e969c8db40bdb9412c7559157b81755a50b8")
relation=false
count=0
lines=src.lines.map do |line|
  relation=line.start_with?("class #{model}::ActiveRecord_Relation ") if line.start_with?("class ")
  if relation && line.start_with?("  def create!: ")
    raise unless line.sub!("?leafable: untyped","?leafable: (#{types.join(" | ")})?")
    count+=1
  end
  line
end
raise unless count==1
File.binwrite(file,lines.join)
b,map=builder(out)
method_for=lambda do |owner,key|
  m=b.build_instance(map.fetch(owner)).methods.fetch(key)
  raise key.to_s unless bound(m,owner=="::Leaf" ? "::Leaf::_Record" : owner)
  m
end
single=lambda do |owner,key|
  m=method_for.call(owner,key)
  raise unless m.method_types.one?
  m.method_types.first.type
end
atoms=lambda do |ty|
  raise ty.to_s unless RBS::Types::Optional===ty && RBS::Types::Union===ty.type
  names=ty.type.types.map(&:to_s)
  raise unless names==types
  names+["nil"]
end
proxy=single.call("::Leaf",:edits).return_type.to_s
input=atoms.call(single.call("::Leaf",:leafable).return_type)
writer=atoms.call(single.call(model,:leafable=).required_positionals.first.type)
tail=b.build_instance(map.fetch("::Leaf")).methods.fetch(:record_moved_to_trash)
raise unless tail.accessibility==:private && tail.method_types.one? && tail.defined_in.to_s=="::Leaf::Editable"
ns=[tree.value]
ns.each{|x|ns.concat(x.compact_child_nodes)}
sites=[]
rows=ns.grep(Prism::CallNode).select{|n|n.name==:create!}.map do |n|
  scope=n.receiver.name
  raise unless n.slice=="edits.#{scope}.create!(leafable: leafable)"
  id=JSON.generate([path,n.location.start_offset,"create!",n.location.end_offset])
  raise unless audit["missing"].include?(id)
  sites<<{site:id,deps:[path,"app/models/leaf.rb","app/models/edit.rb","app/models/leafable.rb",
    "source","effective_rbs","dispatch","owner:Edit","scope:#{scope}","association:edits","role"]}
  rel=single.call(proxy,scope).return_type.to_s
  calls=method_for.call(rel,:create!).method_types.map(&:type).select{|f|f.optional_keywords.key?(:leafable)}
  raise unless calls.one?
  f=calls.first
  raise unless f.required_positionals.empty? && f.required_keywords.empty?
  {model:model,proxy:proxy,scope:scope.to_s,available:scopes,relation:rel,input:input,writer:writer,
   keyword:atoms.call(f.optional_keywords.fetch(:leafable).type),result:f.return_type.to_s,
   tailResult:scope==:trash ? tail.method_types.first.type.return_type.to_s : nil}
end
raise unless rows.map{|r|r[:scope]}.sort==%w[revision trash]
bad=rows.flat_map{|r|[r.merge(available:[]),r.merge(keyword:types),r.merge(input:["untyped"]),
  r.merge(result:"::Leaf"),r.merge(relation:proxy),r.merge(tailResult:"::Leaf")]}
data="#{out}/rows.json"
File.write(data,JSON.generate(rows+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ScopedCreate.lean",data)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*2+[false]*12
audit["entries"].concat(sites)
audit["missing"]-=sites.map{|s|s[:site]}
data="#{out}/partition.json"
File.write(data,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",data)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [audit["entries"].size,audit["missing"].size]
