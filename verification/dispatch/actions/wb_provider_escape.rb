require "json"
require "rbs"
require "fileutils"
require "digest"
root,full,base,out=ARGV
raise if File.exist?(out)
path="app/models/embed_provider.rb"
sha=Digest::SHA256.file(root+"/"+path).hexdigest
raise unless sha=="8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec"
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless JSON.parse(File.read(full+"/facts.json")).dig("inputs","files",path)==sha
src=File.read(base+"/embed_provider.rbs")
build="private def self.build: (untyped entries) ?{ (?) -> untyped } -> ::Array[::EmbedProvider]"
raise unless src.lines.one? { _1.strip==build }
# Only the cached construction, never arbitrary public Resolution.new instances.
plans={
 "self.all"=>["::Array[::EmbedProvider]",[build,"L171 fresh frozen array","L157 frozen Resolution",
   "L147-151 cache initially nil, writes only via resolve","stable cache epoch"]],
 "normalize_host"=>["::String",["L238 standard to_s and downcase"]],
 "hosts"=>["::Array[::String]",["L238 standard to_s and downcase","L214 initialized normally","no incompatible writes through escaped hosts"]]
}
changes={}
plans.each do |name,(type,deps)|
  next if name=="hosts" && ENV["CLOSED_HOSTS"]!="1"
  next if deps.include?(ENV["REVOKE"])
  prefix=name=="normalize_host" ? "(untyped host)" : "()"
  old="def #{name}: #{prefix} ?{ (?) -> untyped } -> "
  raise unless src.lines.one? { _1.include?(old+"untyped") }
  src.sub!(old+"untyped",old+type)
  changes[name]=[type,deps]
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/embed_provider.rbs",src)
File.write(out+".json",JSON.pretty_generate({boot:,sha:,plans:,changes:,verified:false,rename:false,
 assumptions:["stable standard Array/Struct dispatch, no singleton overrides","ordinary initialized receiver, no cache injection"],
 holds:["hosts escapes via public reader","Resolution.providers public construction unrestricted"],
 independent:["L226 fresh string interpolation does not require String input elements"]}))
p changes.keys
