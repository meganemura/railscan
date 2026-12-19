require_relative "wb_endpoint_guard"
require "rbs"
require "fileutils"
root,full,g,out=ARGV
EndpointGuard.sites(root)
raise unless Digest::SHA256.file(File.join(root,"test/test_helpers/client_metadata_document_test_helper.rb")).hexdigest=="b1775e6fb61033128b9cd4e431ae21e845416c8e8efd4f893735a120b77451e6"
input=File.join(g,"oauth/client_metadata_document.rbs")
raise unless Digest::SHA256.file(input).hexdigest=="13dc7981f0a63efccd526cf1f66cdb5bd6302de06d613664da7e38af46bdbe1b"
Dir.mkdir(out)
FileUtils.mkdir_p(out+"/base/oauth")
text=File.read(input)
bound="(singleton(::Net::HTTP) | ::ClientMetadataDocumentTestHelper::FakeHttp)"
old=text.gsub("[Value < #{bound}]","[Value]").sub(/(def self.http: .* -> ).*$/){$1+"untyped"}
File.write(out+"/base/oauth/client_metadata_document.rbs",old)
system({"HOLD"=>""},RbConfig.ruby,__dir__+"/wb_storage_join.rb",root,full,out+"/base",out+"/both",exception:true)
joined=File.read(out+"/both/oauth/client_metadata_document.rbs")
raise unless joined==text.sub(/(def http: .* -> )untyped$/){$1+bound}
{"mixed"=>bound,"live"=>"singleton(::Net::HTTP)","fixture"=>"::ClientMetadataDocumentTestHelper::FakeHttp"}.each do |mode,type|
  branch=joined.sub(/(def http: .* -> ).*$/){$1+type}
  RBS::Parser.parse_signature(branch)
  File.write(out+"/"+mode+".rbs",branch)
end
