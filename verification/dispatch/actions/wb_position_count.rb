require "rbs"
require "json"
require "fileutils"
require "digest"
root,full,index,base,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
pins={"leaf"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca",
 "concerns/positionable"=>"03e80410a78f3c46e301dafa6e76c96b3911e37402ee6e63cae516116f46833a"}
pins.each do |k,d|
  path="app/models/#{k}.rb"
  raise unless facts["inputs"]["files"][path]==d && Digest::SHA256.file(root+"/"+path).hexdigest==d
end
rows=ledger["orders"].select { !_1["single"] && _1["chain"].include?("Positionable") }
raise unless rows.one? && rows.first["host"]=="Leaf" && rows.first["ok"]
sig=File.read(base+"/leaf.rbs")
%w[all other].each do |prefix|
  raise unless sig.lines.one? { _1.strip=="private def #{prefix}_positioned_siblings: () ?{ (?) -> untyped } -> ::Leaf::ActiveRecord_Relation" }
end
common=pins.values+["Leaf#book.leaves.active.positioned","ungrouped synchronous count => Integer"]
ordinal=common+["Leaf#other_positioned_siblings.before(self)","Integer + 1"]
plans={
 "ordinal_position"=>[["positionable"],"::Integer",ordinal],
 "position_as_percentage"=>[["positionable","leaf"],"::Float",ordinal+["Leaf#all_positioned_siblings.count","Float / Integer"]]
}
changes=plans.reject { |k,(_,_,ids)| ids.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(k) }
FileUtils.cp_r(base,out)
changes.each do |name,(files,type,_)|
  files.each do |file|
    path=out+"/"+file+".rbs"
    text=File.read(path)
    defs=RBS::Parser.parse_signature(text).last.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
      .select { _1.kind==:instance && _1.name.to_s==name }
    raise name unless defs.one? && defs.first.overloads.one?
    loc=defs.first.overloads.first.method_type.type.return_type.location
    raise unless loc.source=="untyped"
    text[loc.start_pos...loc.end_pos]=type
    RBS::Parser.parse_signature(text)
    File.write(path,text)
  end
end
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],plans:,changes:,verified:false,rename:false,
 assumes:["ordinary Rails and core methods, closed host set, stable dispatch, normal exits only"]}))
p changes.keys
