require_relative "forward_catalog"
src,proofs,base,out=ARGV
lib="#{src}/activestorage/lib/active_storage/attached"
pin("#{lib}/model.rb","c0e561045af3d6c83d2d21636395480735bc5da508ae1ef0ac24fb7fd1a8f6fc")
pin("#{lib}/changes/create_one.rb","add82ce34e22a79401d2d00d81c6f712aa6805810aa5070a44d0ecc8b15e7716")
pin("#{lib}/changes/delete_one.rb","235eacd626d35a0181f7b32e80a6a58b03d40f221e1a2227f45823e99b78c7c6")
links=JSON.parse(pin(proofs,"cbd34df8df1020254170121538b8b52acc599a278a8ac55b9f98e03a1bc22e56"))[117,117]
rows=links.select{|r|r["proof"]["macro"]=="has_one_attached"}.group_by{|r|[r["owner"],r["proof"]["path"],r["proof"]["start"]]}
raise unless rows.size==4
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
FileUtils.cp("#{base}/certificate.json",out)
b,map=builder(base)
one="::ActiveStorage::Attached::One"
upload="::ActionDispatch::Http::UploadedFile"
ns="::ActiveStorage::Attached::Changes"
changes=%w[CreateOne DeleteOne].map{|k|ns+"::"+k}
[one,upload].each{|k|map.fetch(k)}
File.write("#{out}/sig/attachment_projection.rbs","module #{ns}\nend\n"+changes.map{|k|"class #{k}\nend\n"}.join)
methods=rows.map do |(owner,path,start),rs|
  roles=rs.map{|r|r.fetch("role")}.uniq.sort
  name=roles.first.delete_suffix("_attachment")
  raise unless roles==[name+"_attachment",name+"_blob"]
  d=b.build_instance(map.fetch("::"+owner))
  {name=>["() -> untyped","() -> #{one}"],name+"="=>["(untyped) -> untyped","(#{upload}?) -> (#{changes.join(" | ")})"]}.each do |label,(old,new_type)|
    m=d.methods.fetch(label.to_sym)
    raise unless m.accessibility==:public && m.defs.one? && m.method_types.map(&:to_s)==[old]
    loc=m.defs.first.member.location
    file=loc.buffer.name.to_s.sub(base+"/",out+"/")
    text=File.read(file)
    raise unless text.scan(loc.source).one? && text.sub!(loc.source,"def #{label}: #{new_type}")
    File.write(file,text)
  end
  ["::"+owner,name,path,start]
end
b,map=builder(out)
changes.each{|k|b.build_instance(map.fetch(k))}
contracts=methods.map do |owner,name,path,start|
  d=b.build_instance(map.fetch(owner))
  get,set=[name,name+"="].map do |k|
    m=d.methods.fetch(k.to_sym)
    raise unless m.method_types.one? && m.accessibility==:public
    m.method_types.first.type
  end
  input=set.required_positionals.fetch(0).type
  raise unless RBS::Types::Optional===input
  {owner:owner,name:name,path:path,start:start,getter:get.return_type.to_s,
   input:[input.type.to_s,"nil"],output:set.return_type.types.map(&:to_s)}
end
bad=contracts.flat_map{|c|[c.merge(getter:"Other"),c.merge(input:["::String"]),c.merge(output:[upload])]}
file="#{out}/contracts.json"
File.write(file,JSON.generate(contracts+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/Attachment.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*4+[false]*12
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
