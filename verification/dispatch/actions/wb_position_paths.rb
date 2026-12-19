require "rbs"
require "digest"
require "fileutils"
require "json"
root,full,peer,base,out=ARGV
raise if File.exist?(out)
digest=Digest::SHA256.file(peer).hexdigest
raise unless digest=="fff0077349a27877deef70442cf0eff4d677a5039a60b25b0146d4e6be129032"
data=JSON.parse(File.read(peer))
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot==data.fetch("boot")
files=JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
pins={"app/models/concerns/positionable.rb"=>"03e80410a78f3c46e301dafa6e76c96b3911e37402ee6e63cae516116f46833a",
 "app/models/leaf.rb"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca",
 "db/schema.rb"=>"2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408"}
pins.each { |path,id| raise unless files[path]==id && Digest::SHA256.file(root+"/"+path).hexdigest==id }
src=File.read(base+"/positionable.rbs")
changes={}
if ENV["REVOKE"]!="lock"
  %w[with_positioning_lock insert_at_default_position].each do |name|
    rows=data.fetch("rows").select { _1["key"]==["Positionable","instance",name] }
    raise unless rows.one?
    row=rows.first
    raise unless row["boot"]==boot && row["after"]=="[Result] () ?{ () -> Result } -> Result?"
    prefix="  private def #{name}: "
    raise unless src.lines.one? { _1.chomp==prefix+row["before"] }
    src.sub!(prefix+row["before"],prefix+row["after"])
    changes[name]=[row,"normal block result or transaction rollback; no block cannot yield normally"]
  end
end
unless ENV["REVOKE"]=="score"
  old="private def before_and_after_for: (offset: untyped, moving: untyped) ?{ (?) -> untyped } -> "
  type="[(::Integer | ::Float), (::Integer | ::Float)]"
  raise unless src.sub!(old+"::Array[untyped]",old+type)
  changes["before_and_after_for"]=[type,"private moving is fresh Array","non-null Float pluck; aggregate Float or nil",
    "offset<1 uses Integer fallback","empty pluck and nil maximum raise on nil + gap","ordinary numeric operators"]
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/positionable.rbs",src)
File.write(out+".json",JSON.generate({boot:,digest:,pins:,changes:,verified:false,rename:false,
 assumes:["Leaf only, stable class and relation dispatch","no grouped queries, standard callbacks and transaction"]}))
p changes.keys
