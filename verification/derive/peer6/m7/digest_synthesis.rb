require_relative "mint_replay"
require "fileutils"
require "open3"
execdir,app,prior,out=ARGV
pin("#{execdir}/lower.rb","ec560dafdb59c12e21996868a102b72987491db5e80de537b34cb64ecab413e1")
pin("#{execdir}/inventory.rb","8f31f6efe3896bd893dcea8ebdfb107ccd934c5828fe2dde3a1d60a9d14ecbbc")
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
# No prior RBS or ledger enters synthesis.
lib=[*ARGV.drop(4),out].map{|p|File.absolute_path(p)}.join(":")
FileUtils.cp("#{__dir__}/DigestCall.lean",out)
results=Dir.chdir(out) do
  env={"LEAN_PATH"=>lib}
  log,ok=Open3.capture2e(env,"lean","-o","DigestCall.olean","DigestCall.lean")
  raise log unless ok.success? && !log.include?("sorryAx")
  log,ok=Open3.capture2e(env,"lean","#{__dir__}/DigestSynthesis.lean")
  raise log unless ok.success? && !log.include?("sorryAx")
  JSON.parse(log.lines.last)
end
raise results.inspect unless results==["::String",nil,nil,nil,nil]
rows=JSON.parse(pin("#{prior}/decoded.json","1b4f85dcf35cebe6a648ad16e14bb2b886a110f97737cf03b4eaff884b7c9813"))
row=rows.fetch(355)
raise unless row.values_at("key","status","type")==[["::Leaf","false","fingerprint","return"],"unknown","untyped"]
FileUtils.cp_r("#{prior}/sig",out)
FileUtils.cp("#{prior}/certificate.json",out)
file="#{out}/sig/leaf.rbs"
initial=File.read(file)
def ret(s)
  d=RBS::Parser.parse_signature(s).last.find{|x|x.name.to_s=="::Leaf::_Record"}
  ms=d.members.grep(RBS::AST::Members::MethodDefinition).select{|x|x.name==:fingerprint && x.kind==:instance}
  raise unless ms.one? && ms.first.overloads.one?
  ms.first.overloads.first.method_type.type.return_type
end
def replace(s,t)
  loc=ret(s).location
  s.dup.tap{|x|x[loc.start_pos...loc.end_pos]=t}
end
masked=replace(initial,"untyped")
raise unless ret(masked).to_s=="untyped"
regenerated=replace(masked,results.first)
raise unless ret(regenerated).to_s==results.first && regenerated==initial
File.write(file,regenerated)
File.write("#{out}/masked.rbs",masked)
raise unless row["before"]==results.first && row["decoded"]==results.first
row.merge!("status"=>"same","type"=>results.first,"proof"=>"DigestSynthesis.normal")
File.write("#{out}/decoded.json",JSON.generate(rows))
File.write("#{out}/digest.json",JSON.generate({line:357,sha:,results:,
  premises:"Prism and lowering, matching body and dispatch, successful digest API on String, World simulation",
  revoke:"drop proof and revert ledger to unknown; keep independently inherited RBS unchanged"}))
p rows.group_by{|x|x["status"]}.transform_values(&:size)
p rows.group_by{|x|x["key"].take(3)}.values.map{|g|
  c=g.count{|x|%w[same fill corrected].include?(x["status"])}
  c==g.size ? :full : c.zero? ? :none : :partial
}.tally
