require_relative "mint_replay"
require "fileutils"
base,out,app,mode=ARGV
pins=File.read("#{__dir__}/manual.rb").split("\n__END__\n").last.lines.to_h{|l|sha,path=l.split;[path,sha]}
raise unless pins.size==4
pins.each{|path,sha|pin("#{app}/#{path}",sha)}
rows=JSON.parse(pin("#{base}/decoded.json","e0c43366c1472d752c6a551aad2ba1ee189e884b06476c06871f2429d2c1aeb2"))
expected,read=JSON.parse(pin("#{base}/certificate.json","9735e4142943ef18d703645eeb373b78fda5acc7a57efbf233bc33b888d700fb"))
raise unless expected==read
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
path="demo_content.rbs"
file="#{out}/sig/#{path}"
src=File.read(file)
rules={}
ids={"press"=>[262,270,277],"yield"=>[276],"both"=>[262,270,276,277]}.fetch(mode)
ids.each do |id|
  r=rows.fetch(id-2)
  old=r.fetch("type")
  raise unless old==(id==277 ? "::Hash[::String, ::Page?]" : "::Page?")
  ty=old.sub("::Page?","::Page")
  rules[id]=[ty,id==276 ? :yield : :press]
  r.merge!("type"=>ty,"decoded"=>ty)
end
ids.group_by{|i|rows[i-2]["key"][2]}.each do |name,slots|
  key=JSON.generate([path,"::DemoContent","true",name])
  decl=expected.find{|e|e["key"]==key}
  old=decl.fetch("branches").fetch(0)
  fresh=old.dup
  slots.each do |i|
    from={262=>"::Page? page",270=>"-> ::Page?",276=>"::Page? page",277=>"::Page?]"}.fetch(i)
    raise unless fresh.sub!(from){from.delete("?")}
  end
  anchor="  private def self.#{name}: "
  raise unless src.lines.count(anchor+old+"\n")==1
  src.sub!(anchor+old){anchor+fresh}
  decl["branches"]=[fresh]
  ms=RBS::Parser.parse_signature(src).last.first.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.kind==:singleton && m.name.to_s==name}
  raise unless ms.one?
  read.find{|e|e["key"]==key}["branches"]=ms.first.overloads.map{|o|o.method_type.to_s}
end
raise unless expected==read
File.write(file,src)
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
File.write("#{out}/certificate.json",JSON.generate([expected,read]))
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,rules:rules,
  inherits:"rest2 and manual.rb closed dispatch and frame",
  press:"Page association retained on successful press, map writes exclusively from those returns",
  yield:"fresh parent, scoped persisted links only, visible targets at every yield",
  revoke:"drop affected arm independently, restore rest2 if shared assumptions change"}))
p [mode,rules.keys]
