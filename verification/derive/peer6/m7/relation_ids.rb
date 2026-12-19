require_relative "forward_catalog"
require "prism"
app,facts,root,calc,out=ARGV
audit=JSON.parse(pin("#{root}/partition.json","cb96aa3a78baef2d92ab06a3e24addc02011f62031e39c46550bffa8173f366d")).first
models=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("models")
pin(calc,"bec20cd4732f7f9e389ba68685e9f6f2e6d4654053784507008bf0c371746716")
pin("#{app}/app/models/user.rb","32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3")
path="app/models/book/accessable.rb"
tree=Prism.parse(pin("#{app}/#{path}","918b58c693d88d65a0d9672711d044760264668965ecd52c78ea0fb0baa21515"))
raise unless tree.success?
ns=[tree.value]
ns.each{|n|ns.concat(n.compact_child_nodes)}
calls=ns.grep(Prism::CallNode).select{|x|x.receiver&.slice=="Set" && x.name==:new}
raise unless calls.map(&:slice)==["Set.new(editors)","Set.new(everyone_access? ? User.active.ids : readers)"]
b,map=builder(root)
baseline=lambda{|name|b.build_instance(map.fetch(name)).methods.fetch(:ids)}
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
rows=models.map do |model|
  name="::"+model.fetch("name")
  key=model.fetch("primary_key")
  col=model.fetch("attributes").find{|a|a["name"]==key}
  raise unless key=="id" && col.fetch("null")==false && col.fetch("reads")=="::Integer"
  relation=name+"::ActiveRecord_Relation"
  prior=baseline.call(relation)
  raise unless bound(prior,"::ActiveRecord::Calculations") && prior.method_types.map{|o|o.type.return_type.to_s}==["untyped"]
  {model:name,key:key,nullable:col["null"],readType:col["reads"],relation:relation}
end
raise unless rows.size==20
# Keep the strictly non-null variant outside the general tree.
def render(rows,nullable)
  rows.map do |r|
    "class #{r[:relation]}\n  def ids: () -> ::Array[#{r[:readType]}#{nullable ? '?' : ''}]\nend\n"
  end.join
end
File.write("#{out}/sig/relation_ids.rbs",render(rows,true),mode:"wx")
fresh=render(rows,false)
File.write("#{out}/database_only.rbs",fresh)
decls=RBS::Parser.parse_signature(fresh).last.to_h{|d|[d.name.to_s,d.members.fetch(0).overloads.first.method_type.type.return_type.to_s]}
b,map=builder(out)
rows.each do |r|
  m=baseline.call(r[:relation])
  raise unless bound(m,r[:relation]) && m.method_types.one?
  r[:general]=m.method_types.first.type.return_type.to_s
  r[:fresh]=decls.fetch(r[:relation])
end
s=b.build_singleton(map.fetch("::Set")).methods.fetch(:new)
raise unless s.method_types.any?{|o|o.to_s=="[unchecked out A] (::_Each[A]) -> ::Set[A]"}
scope=b.build_singleton(map.fetch("::User")).methods.fetch(:active)
raise unless scope.method_types.one?
m=b.build_instance(map.fetch("::Book")).methods.fetch(:update_access)
origin=b.build_instance(map.fetch("::Book::Accessable")).methods.fetch(:update_access)
raise unless bound(m,"::Book::_Record") && m.method_types.one? && bound(origin,"::Book::Accessable") && origin.method_types.map(&:to_s)==m.method_types.map(&:to_s)
kw=m.method_types.first.type.required_keywords
input={editors:kw.fetch(:editors).type.to_s,readers:kw.fetch(:readers).type.to_s,active:scope.method_types.first.type.return_type.to_s}
user=rows.find{|x|x[:model]=="::User"}
good=rows.map{|r|[r,nil]}+[[user,input]]
bad=rows.flat_map{|r|[r.merge(nullable:true),r.merge(key:"other"),r.merge(general:r[:fresh]),r.merge(fresh:r[:general])].map{|x|[x,nil]}}
bad<<[user,input.merge(editors:input[:readers])]<<[user,input.merge(active:"::Other")]
file="#{out}/rows.json"
File.write(file,JSON.generate(good+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/RelationIds.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*good.size+[false]*bad.size
calls.each_with_index do |n,i|
  id=JSON.generate([path,n.location.start_offset,"new",n.location.end_offset])
  raise unless audit["missing"].delete(id)
  deps=[path,"source","effective_rbs","dispatch","set","access_inputs"]
  deps+=["app/models/user.rb","owner:User","sync_database_ids"] if i==1
  audit["entries"]<<{site:id,deps:deps}
end
file="#{out}/partition.json"
File.write(file,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [rows.size,audit["entries"].size,audit["missing"].size]
