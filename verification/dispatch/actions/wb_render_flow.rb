require "json"
require "digest"
require "rbs"
require "fileutils"
root,full,prior,out=ARGV
raise if File.exist?(out)
path="app/models/page.rb"
facts=File.read(full+"/facts.json")
sha=Digest::SHA256.file(root+"/"+path).hexdigest
raise unless sha=="4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde"
model=JSON.parse(facts)
raise unless model["inputs"]["files"].fetch(path)==sha
accessors=model["models"].find { _1["name"]=="Page" }["generated_methods"].select { _1["name"].start_with?("preview_renderer") }
file="/page.rbs"
text=File.read(prior+file)
sig=Digest::SHA256.hexdigest(text)
raise unless sig=="66e615c9b8b7b380e6a207f1c2d449f5f3e55c98efbe38ef2a32065ef5cf4613"
# Constructor and writer obligations are local to the producer. The consumer
# can rely independently on the contract of the final call on normal exit.
common=[sha,sig,"Page:lookup"]
producer=common+["cattr_accessor:4","no incompatible renderer writes including inherited writers",
                 "Redcarpet::Markdown.new:6","Redcarpet::Markdown#render:47 String normal return"]
plans={
 rendered_html:producer,
 html_preview:producer+["Page#rendered_html:21","Page#markdown_source","String#first"],
 plain_text:common+["ActionText::Content.new:43","ActionText::Content#to_plain_text:43 String normal return"]
}
changes=plans.reject { |name,ids| ids.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(name.to_s) }
changes.each_key do |name|
  defs=RBS::Parser.parse_signature(text).last.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
    .select { _1.kind==:instance && _1.name==name }
  raise unless defs.one? && defs.first.overloads.one?
  loc=defs.first.overloads.first.method_type.type.return_type.location
  raise unless loc.source=="untyped"
  text[loc.start_pos...loc.end_pos]="::String"
end
RBS::Parser.parse_signature(text)
FileUtils.cp_r(prior,out)
File.write(out+file,text)
File.write(out+".json",JSON.pretty_generate({path:,boot:Digest::SHA256.hexdigest(facts),accessors:,plans:,changes:,
 type:"::String",verified:false,rename:false,assumes:["stable standard API dispatch","no nonlocal return bypassing final call"]}))
p [accessors.size,changes.keys]
