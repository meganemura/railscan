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
# Trial adapter for one all.map(&:method) site. Keep lookup and collection premises separate.
host="Leaf"
file="leaf/searchable"
path="app/models/#{file}.rb"
sha=Digest::SHA256.file(root+"/"+path).hexdigest
raise unless sha==facts["inputs"]["files"][path] && sha=="c18c7efa4a5b37c4569073fed87fdee257559ed24bb521688359ad4620d18d47"
ast=Prism.parse_file(root+"/"+path)
raise unless ast.success?
rows=%w[reindex reindex_all].map.with_index do |name,i|
  single=i==1
  owner="Leaf::Searchable"+(single ? "::ClassMethods" : "")
  orders=ledger["orders"].select { _1["single"]==single && _1["chain"].include?(owner) }
  raise unless orders.one? && orders.first["ok"] && orders.first["host"]==host
  entries=ledger["rows"].select { _1["host"]==host && _1["single"]==single && _1["name"]==name }
  raise unless entries.one?
  row=entries.first
  raise unless row["hold"]==[] && row["owner"]==owner && row["source"]==path
  raise if row["observed"] && row["observed"]["owner"]!=owner
  row
end
fn=ast.value.breadth_first_search { |n| Prism::DefNode===n && n.name==:reindex_all && n.location.start_line==rows.last["line"] }
raise unless fn.body.body.one? && fn.body.body.first.slice=="all.map &:reindex"
sig=File.read(base+"/"+file+".rbs")
raise unless sig.lines.one? { _1.strip=="def reindex: () ?{ (?) -> untyped } -> ::Integer?" }
lookup=rows.first["ids"]+["ordinary Leaf including generated record surface","SQLite changes.nonzero? and transaction self","stable reindex lookup"]
collection=lookup+rows.last["ids"]+["all yields Leaf only","map with public Symbol#to_proc preserves nil elements"]
changes={}
FileUtils.cp_r(base,out)
{"leaf"=>{"Leaf::_Record"=>"reindex","Leaf::ActiveRecord_Relation"=>"reindex_all",
 "Leaf::ActiveRecord_Associations_CollectionProxy"=>"reindex_all"},
 file+"/class_methods"=>{"Leaf::Searchable::ClassMethods"=>"reindex_all"}}.each do |stem,targets|
  dest=out+"/"+stem+".rbs"
  src=File.read(dest)
  decls=RBS::Parser.parse_signature(src).last
  edits=targets.filter_map do |owner,name|
    deps=name=="reindex" ? lookup : collection
    next if deps.include?(ENV["REVOKE"])
    decl=decls.find { _1.name.to_s.delete_prefix("::")==owner }
    defs=decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.kind==:instance && _1.name.to_s==name }
    raise unless defs.one? && defs.first.overloads.one?
    if owner.start_with?("Leaf::ActiveRecord")
      raise unless defs.first.annotations.any? { _1.string=="forwards_to: ::Leaf::Searchable::ClassMethods#reindex_all" }
    end
    loc=defs.first.overloads.first.method_type.type.return_type.location
    raise unless loc.source=="untyped"
    type=name=="reindex" ? "::Integer?" : "::Array[::Integer?]"
    changes[owner]=[name,type,deps]
    [loc.start_pos,loc.end_pos,type]
  end
  edits.sort.reverse_each { |a,b,t| src[a...b]=t }
  RBS::Parser.parse_signature(src)
  File.write(dest,src)
end
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],rows:,changes:,verified:false,rename:false}))
p changes.keys
