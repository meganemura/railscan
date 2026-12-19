require "json"
require "digest"
require "rbs"
require "rbconfig"
root,full,base,impl,out=ARGV
# Reuse source, action, implementation and parent checks.
raise unless system(RbConfig.ruby,File.join(__dir__,"wb_edit_entry.rb"),*ARGV)
proof=JSON.parse(File.read(out+".json"))
names=proof.fetch("rows").first.fetch("candidates")
raise unless names==%w[Page Section Picture]
models=JSON.parse(File.read(full+"/facts.json")).fetch("models")
owners=models.select{|m|m.fetch("generated_methods",[]).any?{|r|r["name"]=="leafable_class"}}
raise unless owners.map{|m|m["name"]}.sort==%w[Edit Leaf]
ledger={}
owners.each do |m|
  owner=m.fetch("name")
  assoc=m.fetch("associations").find{|a|a["name"]=="leafable"}
  raise unless assoc.values_at("macro","foreign_key")==["belongs_to","leafable_id"]
  attr=m.fetch("attributes").find{|a|a["name"]==assoc["foreign_key"]}
  raise unless attr["reads"]=="::Integer"
  path="/"+owner.downcase+".rbs"
  source=File.read(base+path)
  raise unless Digest::SHA256.hexdigest(source)=={"Edit"=>"f0ef1c4c9c3c4243b5d07e5ac20d41a47456487475fe0b6e3f0f1eabd76e9d19","Leaf"=>"e94732ae40092dc4bf54a876174247881f00b26c717ada1f2d2ddf2a071abd4f"}.fetch(owner)
  rules=proof.fetch("family_rules").dup
  names.each do |name|
    rules[name.downcase+"_id"]=[attr["reads"]+"?",["#{owner}.id_reader","#{owner}.#{name}.query"]]
  end
  rules.each do |name,(type,deps)|
    deps=deps+["#{owner}.#{name}.dispatch"]
    deps=deps+["#{owner}.leafable_class.dispatch"] if name=="leafable_name"
    next if proof.fetch("hold").intersect?(deps)
    hits=m.fetch("generated_methods").select{|r|r["name"]==name.delete_prefix("self.") && r["singleton"]==name.start_with?("self.")}
    raise unless hits.one? && hits.first.values_at("visibility","parameters")==["public",[]]
    head="  def #{name}: () ?{ (?) -> untyped } -> "
    raise unless source.sub!(head+"untyped",head+type)
    ledger[[owner,name].join("/")]={type:,deps:,generated:hits.first}
  end
  RBS::Parser.parse_signature(source)
  File.write(out+path,source)
end
File.write(out+".family",JSON.pretty_generate({ledger:,boot:proof["boot"],sha:proof["sha"],
  assumptions:"ordinary generated lookup, matching keys, typed attribute reads including unsaved nil",
  verified:false,rename:false}))
puts ledger.size
