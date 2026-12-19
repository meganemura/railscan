require_relative "forward_catalog"
app,base,out=ARGV
src=pin("#{app}/test/test_helpers/client_metadata_document_test_helper.rb","b1775e6fb61033128b9cd4e431ae21e845416c8e8efd4f893735a120b77451e6")
caller_src=pin("#{app}/app/models/oauth/client_metadata_document.rb","e5bc41cecdb67e5e4e9971f0984f54f42aa02bc8ca6e9535094953a45f755c74")
def nodes(src)
  tree=Prism.parse(src)
  raise unless tree.success?
  xs=[tree.value]
  xs.each{|n|xs.concat(n.compact_child_nodes)}
end
fn=nodes(src).grep(Prism::DefNode).select{|n|n.name==:read_body}
raise unless fn.one? && fn.first.body.slice=='body.scan(/.{1,1024}/m).each { yield it }'
calls=nodes(caller_src).grep(Prism::CallNode).select{|n|n.name==:read_body}
raise unless calls.one? && calls.first.block.parameters.slice=="|chunk|" &&
  calls.first.block.body.body.first.slice=="body << chunk"
require File.expand_path("#{app}/test/test_helpers/client_metadata_document_test_helper.rb")
klass=ClientMetadataDocumentTestHelper::FakeHttp::Response
samples=["","a\nb","猫"*1025,"x"*3073].map do |body|
  r=klass.new("200",body)
  chunks=[]
  result=r.read_body{|chunk|chunks<<chunk; false}
  raise unless result==chunks && chunks.all?{|v|v.is_a?(String)} && chunks.join==body
  [body.size,chunks.map(&:length)]
end
raise unless klass.new("200","").read_body==[]
r=klass.new("200","x")
raise unless r.read_body{break false}==false
begin
  r.read_body
  raise "missing block should fail"
rescue LocalJumpError
end
fake=Object.new
def fake.scan(*) = [false]
r.body=fake
seen=[]
r.read_body{|x|seen<<x}
raise unless seen==[false]
abort unless system("lean","#{__dir__}/ScanYield.lean")
digest=case ARGV.fetch(3,"view")
when "view" then "28b355cf927482fe1577ee3e3e23976376fa209a9ea49da3b483d322eacf2338"
when "combined" then "5915729b484ae4ed433771a6c460496f399520d0b376fa2d1700c8fca50afe08"
else raise "unexpected input profile"
end
expected,decoded=JSON.parse(pin("#{base}/certificate.json",digest))
raise unless expected==decoded
key=["client_metadata_document_test_helper/fake_http/response.rbs","::ClientMetadataDocumentTestHelper::FakeHttp::Response","false","read_body"]
before="() ?{ (?) -> untyped } -> ::Array[::String]"
after="() ?{ (::String) -> untyped } -> ::Array[::String]"
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
file="#{out}/sig/#{key.first}"
text=File.read(file)
raise unless text.sub!("def read_body: #{before}","def read_body: #{after}")
File.write(file,text)
member=RBS::Parser.parse_signature(File.read(file)).last.first.members.grep(RBS::AST::Members::MethodDefinition).find{|m|m.name==:read_body}
[expected,decoded].each_with_index do |ledger,i|
  matches=ledger.select{|e|JSON.parse(e["key"])==key}
  raise unless matches.one? && matches.first["branches"]==[before]
  matches.first["branches"]=i.zero? ? [after] : branches(member)
end
raise unless expected==decoded
File.write("#{out}/certificate.json",JSON.generate([expected,decoded]))
p samples
abort unless system(RbConfig.ruby,"#{__dir__}/effective.rb",out,"#{out}/effective")
