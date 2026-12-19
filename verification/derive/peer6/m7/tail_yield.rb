require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pin("#{app}/test/test_helpers/client_metadata_document_test_helper.rb","b1775e6fb61033128b9cd4e431ae21e845416c8e8efd4f893735a120b77451e6")
pin("#{app}/app/models/oauth/client_metadata_document.rb","e5bc41cecdb67e5e4e9971f0984f54f42aa02bc8ca6e9535094953a45f755c74")
a=JSON.parse(pin("#{prior}/decoded.json","527dde1aa81c0c2124462dcdaa2371700c0cd4de5671a7668e1189dad0753f00"))
e,d=JSON.parse(pin("#{prior}/certificate.json","ea97bd884b85877937bb4f7d7f66193a0b078b40870cb7c42ec5233d9d7dab3d"))
raise unless e==d
timeouts=a.fetch(589)["type"]
raise unless timeouts.start_with?("{ open_timeout: ") && !timeouts.include?("untyped")
opts="::String | true | ::ActiveSupport::Duration | ::Float"
record="{ host: ::String, proxy: nil, ipaddr: ::String, use_ssl: true, "+timeouts.delete_prefix("{ ")
rules={253=>[opts,591,574],246=>["::Array[#{record}]",252,255,253,591],
       251=>["R",247,:yield_response],256=>["R",:yield_self]}
yields={251=>"::ClientMetadataDocumentTestHelper::FakeHttp::Response",256=>"self"}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,yields:yields,
  assumptions:["closed test entry keywords, no host/proxy override, only append/clear",
    "normal prefix, no break, single tail yield, typed normal and next exits",
    "manual mapping to yieldOne, no generalization to other block shapes"],
  withdrawal:"drop overlay on changed options, mappings or callback contract"}))
apply_overlay(prior,out,a,e,d,rules,yields:yields)
methods=RBS::Parser.parse_signature(File.read("#{out}/sig/#{a[249]["path"]}")).last.first.members.grep(RBS::AST::Members::MethodDefinition)
checks=yields.map do |i,arg|
  m=methods.find{|x|x.name.to_s==a[i-2]["key"][2]}.overloads.first.method_type
  raise unless m.type_params.map(&:name)==[:R] && m.block.required &&
    m.block.type.required_positionals.map{|x|x.type.to_s}==[arg]
  pair=[m.block.type.return_type,m.type.return_type]
  raise unless pair.all?{|v|RBS::Types::Variable===v && v.name==:R}
  pair.map{|v|v.name.to_s}
end
file="#{out}/Check.lean"
source=File.read(File.join(__dir__,"TailYield.lean"))
(checks+[["R","S"],["S","S"]]).each_with_index do |(x,y),i|
  source+="\nexample : TailYield.identityOf #{x.dump} #{y.dump} = #{i<2} := rfl\n"
end
File.write(file,source)
log,ok=Open3.capture2e("lean",file)
puts log
raise unless ok.success? && !log.include?("sorryAx")
