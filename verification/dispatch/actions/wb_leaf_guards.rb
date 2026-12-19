require "rbs"
require "json"
require "fileutils"
require "digest"
root,full,index,base,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
pins={"editable"=>"f4a1589e01e4eca54021c987a2d6801139aa61159fa5b07fb79861c91aa3e371",
 "searchable"=>"c18c7efa4a5b37c4569073fed87fdee257559ed24bb521688359ad4620d18d47"}
pins.each do |k,d|
  path="app/models/leaf/#{k}.rb"
  raise unless facts["inputs"]["files"][path]==d && Digest::SHA256.file(root+"/"+path).hexdigest==d
  rows=ledger["orders"].select { !_1["single"] && _1["chain"].include?("Leaf::"+k.capitalize) }
  raise unless rows.one? && rows.first["host"]=="Leaf" && rows.first["ok"]
end
raise unless File.read(base+"/leaf.rbs").include?("def edits: () -> ::Edit::ActiveRecord_Associations_CollectionProxy")
age=[pins["editable"],"Leaf#edits","empty? short circuit","last.created_at before?","missing last or timestamp raises"]
change=[pins["editable"],"ordinary selection result","ActiveSupport#present?"]
terms=[pins["searchable"],"private calls closed","SQLite highlight text when truthy","String#scan one required capture","Array#flatten.uniq.sort_by.reverse"]
plans={
 "last_edit_old?"=>[["leaf/editable"],"bool",age],
 "will_change_leafable?"=>[["leaf/editable"],"bool",change],
 "record_new_edit?"=>[["leaf/editable"],"bool",age+change],
 "unique_matching_terms"=>[["leaf/searchable"],"::Array[::String]",terms],
 "matches_for_highlight"=>[["leaf/searchable","leaf"],"::Array[::String]",terms+["falsey terms or content returns []"]]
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
