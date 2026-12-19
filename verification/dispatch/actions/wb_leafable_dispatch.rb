require "rbs"
require "json"
require "digest"
require "fileutils"
require "prism"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
facts=JSON.parse(File.read(full+"/facts.json"))
previous=JSON.parse(File.read(base+".json"))
raise unless previous.fetch("boot")==boot
parent="LeafablesController"
path="app/controllers/leafables_controller.rb"
sha=Digest::SHA256.file(root+"/"+path).hexdigest
raise unless facts["inputs"]["files"][path]==sha && sha=="613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6"
ns=facts["namespaces"].to_h { [_1["name"],_1] }
hosts=[parent]
hosts.each { |k| ns.each { |n,v| hosts << n if v["superclass"]==k && !hosts.include?(n) } }
entries=hosts.map do |host|
  raise unless ns[host]["prepends"].empty?
  raise unless facts["controllers"].any? { _1["name"]=="::"+host && _1["actions"].include?("new") }
  next {host:,exit:"raise",type:"bot",sha:} if host==parent
  candidates=previous["changes"].select { _1.dig("plan","owner")==host && _1.dig("plan","name")=="leafable_params" }
  next {host:,exit:"unknown",reason:"no current constructor evidence"} if candidates.empty?
  raise unless candidates.one?
  c=candidates.first
  file,_,id=c["plan"]["site"]
  raise unless Digest::SHA256.file(root+"/"+file).hexdigest==id
  body=Prism.parse_file(root+"/"+file).value.breadth_first_search { |n| Prism::DefNode===n && n.name==:new_leafable }
  raise unless body.body.body.one? && body.body.body.first.location.start_line==c["pos"].first && c["target"].last=="new"
  model="::"+c["target"].first
  model_file=facts["models"].find { _1["name"]==c["target"].first }.fetch("path")
  signature=File.read(base+"/"+model_file.delete_prefix("app/models/").delete_suffix(".rb")+".rbs")
  raise unless signature.include?("| "+c.fetch("sig")+"\n")
  raise unless File.read(base+"/"+c["plan"]["file"]+".rbs").include?("private def leafable_params: () ?{ (?) -> untyped } -> ::ActionController::Parameters")
  {host:,exit:"new",type:"("+model+" & "+model+"::_Unsaved)",evidence:c}
end
FileUtils.cp_r(base,out)
changes={}
def patch(out,stem,name,type)
  dest=out+"/"+stem+".rbs"
  src=File.read(dest)
  prefix="def #{name}: () ?{ (?) -> untyped } -> "
  raise name unless src.lines.one? { _1.include?(prefix+"untyped") }
  src.sub!(prefix+"untyped",prefix+type)
  RBS::Parser.parse_signature(src)
  File.write(dest,src)
end
normal=entries.reject { _1[:exit]=="raise" }
valid=normal.reject { |r| r[:exit]=="unknown" || r[:host]==ENV["REVOKE"] || ENV["REVOKE"]=="constructors" }
valid.each do |row|
  patch(out,row[:evidence].dig("plan","file"),"new_leafable",row[:type])
  changes[row[:host]]=row[:type]
end
# A missing branch cannot be dropped from a may-union. Parent declarations
# include virtual overrides even when direct invocation raises.
if !normal.empty? && normal==valid && ENV["REVOKE"]!="closed"
  union="("+normal.map { _1[:type] }.join(" | ")+")"
  {"new_leafable"=>union,"new"=>union,"leafable_params"=>"::ActionController::Parameters"}.each do |name,type|
    patch(out,"leafables_controller",name,type)
    changes[parent+"#"+name]=type
  end
end
File.write(out+".json",JSON.pretty_generate({boot:,entries:,changes:,verified:false,rename:false,
 assumes:["stable lookup and ordinary constructor dispatch","parent declarations cover all boot descendants, no external subclass","normal callback continuation only"]}))
p changes.keys
