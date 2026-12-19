require "json"
require "rbs"
require "fileutils"
require "rbconfig"
root,full,base,out=ARGV
raise if File.exist?(out) || File.exist?(out+".json")
hold=ENV.fetch("HOLD","").split(",")
raise unless (hold-%w[callback book_id id delegated page_id edit_id]).empty?
def run(name,hold,*args)
  system({"HOLD"=>hold.join(",")},RbConfig.ruby,File.join(__dir__,name+".rb"),*args,exception:true)
end
search=out+".search"
scope=out+".scope"
run("wb_search_entry",(hold & %w[callback book_id]).any? ? ["callback"] : (hold.include?("id") ? ["scalar_id"] : []),root,full,base,search)
run("wb_callback_paths",hold,root,full,search,scope)
facts=JSON.parse(File.read(full+"/facts.json"))
name="::Pages::EditsController"
routes=facts["routes"].select{|r|r["controller"]==name}
raise unless routes.one? && routes.first.values_at("action","line","reason")==["show",71,nil]
controller=facts["controllers"].find{|c|c["name"]==name}
raise unless controller["actions"].include?("show")
callbacks=controller["callbacks"].last(3)
raise unless callbacks.map{|c|c["method"]}==%w[set_leaf ensure_editable set_edit] &&
  callbacks.all?{|c|!c["conditional"] && !c["only"] && c["except"].empty?}
raise unless File.read(base+"/user.rbs").include?("def leaves: () -> ::Leaf::ActiveRecord_Associations_CollectionProxy")
raise unless File.read(base+"/leaf.rbs").include?("def edits: () -> ::Edit::ActiveRecord_Associations_CollectionProxy")
FileUtils.cp_r(scope,out)
rules=[
  ["page_leaf_scoped","set_leaf","::Leaf",%w[page_id]],
  ["pages/edits_controller","set_edit","::Edit?",%w[page_id edit_id]]
]
rules.each do |owner,method,type,deps|
  next unless (deps & hold).empty?
  path=out+"/"+owner+".rbs"
  src=File.read(path)
  old="  private def #{method}: () ?{ (?) -> untyped } -> untyped\n"
  raise unless src.scan(old).one?
  src.sub!(old,old.sub(/untyped$/,type))
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
File.write(out+".json",JSON.pretty_generate({hold:,routes:,callbacks:,rules:,search:,scope:,
  assumptions:["separate controller and concern dispatch; ordinary authenticated current user",
    "scalar nested path keys; no overrides or later writes; forbidden stops chain",
    "latest branch last may return nil; other branch single find raises or returns edit"],
  verified:false,rename:false}))
