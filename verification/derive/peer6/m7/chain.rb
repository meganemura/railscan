require File.expand_path("witness",ARGV.fetch(0))
require "rbs"
require "open3"
_,root,sig,file=ARGV
bytes=File.binread("#{root}/app/models/demo_content.rb")
sha=Digest::SHA256.hexdigest(bytes)
raise unless sha=="e8b29470c36c472835b2805862e59aae6efb6c1ef04a7b8ac66d19a2c1c63756"
defs=[]
Inventory.walk(Prism.parse(bytes).value){|n,o,s|defs << n if o=="DemoContent" && s && n.name==:create_manual}
raise unless defs.one?
pair=JSON.parse(JSON.generate(Witness.pair(defs.first,sha)))
a,b=pair.fetch("src").fetch("pair").fetch_values("first","last")
k=a.fetch("assign")
raise if k.fetch("fieldWrite")
f=k.fetch("rhs").fetch("one")
g=b.fetch("one")
raise unless g.dig("arg","variable","key")==k.fetch("key")
decls=RBS::Parser.parse_signature(File.read("#{sig}/demo_content.rbs")).last
raise unless decls.one? && decls.first.name.to_s=="::DemoContent"
read_sig=lambda do |name|
  m=decls.first.members.select{|x|x.name==name && x.kind==:singleton}
  raise unless m.one? && m.first.overloads.one?
  t=m.first.overloads.first.method_type.type
  raise unless t.required_positionals.one? && t.optional_positionals.empty? && !t.rest_positionals && t.trailing_positionals.empty? && t.required_keywords.empty? && t.optional_keywords.empty? && !t.rest_keywords
  [t.required_positionals.first.type,t.return_type].each{|x|raise if x.to_s.include?("untyped")}
  {arg:t.required_positionals.first.type.to_s,ret:t.return_type.to_s}
end
e={ir:pair.fetch("ir"),x:f.fetch("arg").fetch("variable").fetch("key"),f:f.fetch("site"),y:k.fetch("key"),g:g.fetch("site"),
   outer:read_sig.call(:create_manual),first:read_sig.call(:create_book),second:read_sig.call(:load_markdown_pages)}
raise unless e[:f].end_with?(":create_book:0") && e[:g].end_with?(":load_markdown_pages:1")
tests=[e,e.merge(y:"unused"),e.merge(f:e[:g]),e.merge(first:e[:first].merge(ret:"::Integer")),e.merge(outer:e[:outer].merge(ret:"::String")),e.merge(outer:e[:outer].merge(arg:"::String"))]
File.write(file,JSON.pretty_generate(tests))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Chain.lean"),file)
puts log
raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true,false,false,false,false,false]
