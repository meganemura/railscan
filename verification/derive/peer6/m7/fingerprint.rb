require_relative "mint_replay"
require "fileutils"
require "open3"
execdir,app,prior,out=ARGV
pin("#{execdir}/lower.rb","ec560dafdb59c12e21996868a102b72987491db5e80de537b34cb64ecab413e1")
require File.expand_path("lower",execdir)
sha="6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca"
src=pin("#{app}/app/models/leaf.rb",sha)
trees=[]
Inventory.walk(Prism.parse(src).value) do |d,o,s|
  next unless d.name==:fingerprint
  raise unless o=="Leaf" && !s && !d.parameters
  trees<<Lower.new(sha).expr(d.body)
end
raise unless trees.one?
raw=JSON.generate(trees.first)
trees<<JSON.parse(raw.sub(":hexdigest:",":other:"))
trees<<JSON.parse(raw.sub(":Digest::SHA256:",":Other:"))
trees<<JSON.parse(raw.sub('"op":"interp"','"op":"array"'))
bad=JSON.parse(raw)
bad["node"]["xs"][0]["node"]["xs"][1]["node"]["xs"][0]={"node"=>{"op"=>"return","arg"=>"","xs"=>[{"node"=>{"op"=>"nil","arg"=>"","xs"=>[]}}]}}
trees<<bad
Dir.mkdir(out)
path="#{out}/trees.json"
File.write(path,JSON.generate(trees))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"DigestCall.lean"),path)
puts log
raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true,false,false,false,false]
rows=JSON.parse(pin("#{prior}/decoded.json",ARGV[5]=="rest2" ? "e0c43366c1472d752c6a551aad2ba1ee189e884b06476c06871f2429d2c1aeb2" : "4f07ba1844b9e6a4130aa412b647535d34e5eb73f552facc83cefcde29c195c9"))
r=rows.fetch(355)
raise unless r.values_at("key","type","before")==[["::Leaf","false","fingerprint","return"],"untyped","::String"]
decl=RBS::Parser.parse_signature(File.read("#{prior}/sig/leaf.rbs")).last.find{|c|c.name.to_s=="::Leaf::_Record"}
ms=decl.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.name==:fingerprint && m.kind==:instance}
raise unless decl.name.to_s=="::Leaf::_Record" && ms.one? && ms.first.overloads.map{|o|o.method_type.type.return_type.to_s}==["::String"]
if ARGV[5]=="rest2"
  require_relative "return_boundary"
  ReturnBoundary.check(rows,ARGV.fetch(4),out)
  exit
end
r["proof"]="interface_only"
FileUtils.cp_r("#{prior}/sig",out)
FileUtils.cp("#{prior}/certificate.json",out)
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
File.write("#{out}/ledger.json",JSON.pretty_generate({sha:sha,rules:{357=>["::String",:digest_string]},
  assumptions:["Prism lowering, exact call dispatch, successful hexdigest on string returns string"],
  withdrawal:"revoke proof only, inherited declaration unchanged"}))
p rows.group_by{|x|x["key"].take(3)}.values.map{|g|g.count{|x|x["type"].include?("untyped")}.then{|n|n==0 ? :full : n==g.size ? :missing : :partial}}.tally
origin=JSON.parse(File.read("#{ARGV.fetch(4)}/effective.json"))
raise unless origin.first==origin.last && origin.last.size==613
keys=origin.last.filter_map do |entry|
  key,declared=JSON.parse(entry["key"])
  JSON.parse(key).drop(1) if declared.end_with?("::_Record")
end
subset=rows.select{|x|keys.include?(x["key"].take(3))}
raise unless keys.include?(r["key"].take(3)) && subset.size==17
p [keys.size,subset.size,subset.count{|x|x["type"]!="untyped"}]
File.write("#{out}/interfaces.json",JSON.pretty_generate(subset))
