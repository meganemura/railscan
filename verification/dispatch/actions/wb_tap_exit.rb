require "rbs"
require "json"
require "fileutils"
require "digest"
root,full,index,base,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
require "prism"
file="leaf/editable"
pins={file=>"f4a1589e01e4eca54021c987a2d6801139aa61159fa5b07fb79861c91aa3e371",
 "leaf"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca",
 "leafable"=>"68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903"}
sources=pins.map do |stem,d|
  path="app/models/#{stem}.rb"
  raise unless facts["inputs"]["files"][path]==d && Digest::SHA256.file(root+"/"+path).hexdigest==d
  [stem,File.read(root+"/"+path)]
end.to_h
orders=ledger["orders"].select { !_1["single"] && _1["chain"].include?("Leaf::Editable") }
raise unless orders.one? && orders.first["ok"] && orders.first["host"]=="Leaf"
ast=Prism.parse(sources[file])
fn=ast.value.breadth_first_search { |n| Prism::DefNode===n && n.name==:dup_leafable_with_attachments }
tap=fn.body.body.last
raise unless tap.name==:tap && tap.receiver.slice=="leafable.dup" && tap.block.is_a?(Prism::BlockNode)
raise if tap.block.breadth_first_search { |n| [Prism::BreakNode,Prism::ReturnNode].include?(n.class) }
types=sources["leafable"].match(/TYPES = %w\[ ([A-Za-z ]+) \]/)[1].split
raise unless sources["leaf"].include?("delegated_type :leafable, types: Leafable::TYPES")
sig=File.read(base+"/"+file+".rbs")
branches=%w[update_and_record_edit update_without_recording_edit].map do |name|
  lines=sig.lines.select { _1.include?("private def #{name}:") }
  raise unless lines.one? && lines.first.end_with?(" -> bool?\n")
  lines.first.strip
end
plans={
 "dup_leafable_with_attachments"=>[[file],"("+types.map { "::"+_1 }.join(" | ")+")",
   pins.values+["private entries only via valid delegated types","nonrecord nil fails before tap exit",
   "dup preserves nominal class","standard tap returns receiver; no nonlocal exit"]],
 "edit"=>[[file,"leaf"],"bool?",[pins[file],"stable private dispatch","transaction rollback may return nil",*branches]]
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
