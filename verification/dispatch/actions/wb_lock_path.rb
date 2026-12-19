require "json"
require "digest"
require "rbs"
require "fileutils"
root,full,index,prior,base,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
ledger,generated=[index,prior].map { JSON.parse(File.read(_1)) }
raise unless [ledger,generated].all? { _1["boot"]==boot }
pins={"concerns/positionable"=>"03e80410a78f3c46e301dafa6e76c96b3911e37402ee6e63cae516116f46833a",
      "leaf"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca"}
pins.each do |name,sha|
  path="app/models/#{name}.rb"
  raise unless facts["inputs"]["files"][path]==sha && Digest::SHA256.file(root+"/"+path).hexdigest==sha
end
attr=facts["models"].find { _1["name"]=="Leaf" }["attributes"].find { _1["name"]=="position_score" }
raise unless attr["reads"]=="::Float" && attr["null"]==false
edges=ledger["rows"].select { _1["host"]=="Leaf" && _1["owner"]=="Positionable" }.flat_map { _1["edges"] }
site=edges.find { _1["site"].drop(1)==[46,22,"before_and_after_for"] }
raise unless site["hold"]==["block self"] && site["candidates"]==["Positionable"]
gen=generated["plans"].select { _1["generated"] }
raise unless gen.map { _1["name"] }.sort==%w[all_positioned_siblings other_positioned_siblings positioning_parent]
relation=gen.flat_map { _1["ids"] }.uniq+["ungrouped relation","ordinary scope lookup"]
lock=site["ids"]+["Leaf#book","Positionable#with_positioning_lock:114","Book#with_lock yields lexical self",
 "no other private entries","moving literal Array:45"]
count=relation+["Relation#count no block"]
plans={
 ordinal_position:["::Integer",count+["before preserves ungrouped"]],
 before_and_after_for:["[(::Float | ::Integer), (::Float | ::Integer)]",relation+lock+
   ["Array#count:90","Float nonnull pluck","min/max numeric","nil + gap raises","standard arithmetic"]]
}
plans[:position_as_percentage]=["::Float",plans[:ordinal_position].last+["Integer#to_f","Float#/"]]
file="/positionable.rbs"
text=File.read(base+file)
raise unless Digest::SHA256.hexdigest(text)=="c48eb31760a85c5415069b1bb0c4a73e3faedbdf9082aca916094a04d0fdf7ac"
changes=plans.reject { |k,(_,ids)| ids.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(k.to_s) }
changes.each do |name,(type,_)|
  methods=RBS::Parser.parse_signature(text).last.first.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name==name }
  raise unless methods.one? && methods.first.overloads.one?
  loc=methods.first.overloads.first.method_type.type.return_type.location
  raise unless ["untyped","::Array[untyped]"].include?(loc.source)
  text[loc.start_pos...loc.end_pos]=type
end
RBS::Parser.parse_signature(text)
FileUtils.cp_r(base,out)
File.write(out+file,text)
File.write(out+".json",JSON.pretty_generate({boot:,site:,plans:,changes:,lock:,attr:,verified:false,rename:false,
 assumes:generated["assumes"]+["ordinary dispatch, stable host, no refinements, no rebinding of block self"]}))
p changes.keys
