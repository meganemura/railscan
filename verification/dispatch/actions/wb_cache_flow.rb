require "json"
require "rbs"
require "digest"
require "fileutils"
root,full,prior,out=ARGV
raise if File.exist?(out)
path="app/models/embed_provider.rb"
sha=Digest::SHA256.file("#{root}/#{path}").hexdigest
raise unless sha=="8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec"
facts=File.read(full+"/facts.json")
raise unless JSON.parse(facts)["inputs"]["files"][path]==sha
file="/embed_provider.rbs"
text=File.read(prior+file)
sig=Digest::SHA256.hexdigest(text)
raise unless sig=="09c3d65aa8c1623cda7c917d4c1b7c46c3084b8198870f2db82e644c19260fe4"
# Reviewed source-bound transfers. Resolution can also be constructed externally:
# narrow the providers field only on this private cache path.
common=[sha,sig,"EmbedProvider:lookup","ordinary dispatch and stable constants"]
build=common+["Kernel#Array","Array#filter_map","Array#map","EmbedProvider.new","Array#freeze"]
cache=common+["resolve:157","closed @resolution writes","cache hit:149","cache miss:150",
              "source array never nil","Resolution#source","Struct#freeze"]
all=build+cache+["Resolution.new:157 slot 3","Resolution#providers:83"]
plans={
 build:["::Array[::EmbedProvider]",build],
 resolution:["::EmbedProvider::Resolution",cache],
 all:["::Array[::EmbedProvider]",all],
 match:["::EmbedProvider?",all+["early nil:89,92","Array#find","one argument block"]],
 csp_frame_sources:["(::Array[::String] | [:none] | nil)",all+["configured? false:107","Symbol#to_proc",
   "EmbedProvider#csp_sources","Array#flat_map","Array#uniq","Array#presence","empty fallback:108"]]
}
changes=plans.reject { |name,(_,deps)| deps.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(name.to_s) }
changes.each do |name,(type,_)|
  methods=RBS::Parser.parse_signature(text).last.first.members.grep(RBS::AST::Members::MethodDefinition)
    .select { _1.kind==:singleton && _1.name==name }
  raise unless methods.one? && methods.first.overloads.one?
  loc=methods.first.overloads.first.method_type.type.return_type.location
  raise unless loc.source=="untyped"
  text[loc.start_pos...loc.end_pos]=type
end
RBS::Parser.parse_signature(text)
FileUtils.cp_r(prior,out)
File.write(out+file,text)
File.write(out+".json",JSON.pretty_generate({boot:Digest::SHA256.hexdigest(facts),path:,plans:,changes:,
  assumes:["prior RBS, standard Ruby and ActiveSupport, normal exits, no external cache writes, no subclass changes"],
  verified:false,rename:false}))
p changes.keys
