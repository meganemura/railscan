require "digest"
require "json"
require "fileutils"
require "prism"
require "rbs"
root,base,prior,out=ARGV
raise if File.exist?(out)
pins={"test/test_helper.rb"=>"bf2d17ef15e6705bf5128eb8783fa0e2d5eb2c3ca0674ae306b4197461a780e8",
      "test/test_helpers/oauth_test_helper.rb"=>"94145166342233d48d330b427846b3e06138b8c023e45c9c78594ac37471c7e0"}
pins.each{|p,h|raise p unless Digest::SHA256.file(root+"/"+p).hexdigest==h}
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb")
refs=IO.popen(["git","-C",root,"grep","-l","-w","OauthTestHelper","--","*.rb"], &:read).lines.map(&:chomp)
raise unless refs.sort==pins.keys.sort
tree=Prism.parse_file(root+"/test/test_helper.rb")
raise unless tree.success?
node=tree.value.breadth_first_search{|n|Prism::CallNode===n && n.name==:include && n.location.start_line==14}
raise if node.receiver
order=node.arguments.arguments.map{|n|raise unless Prism::ConstantReadNode===n;n.name.to_s}.reverse
raise unless order[1]=="OauthTestHelper"
needs=%w[test_phase lexical_host ordinary_include closed_constants no_direct_hook_call stable_lookup]
hold=ENV.fetch("HOLD","").split(",")
raise unless (hold-needs).empty?
FileUtils.cp_r(prior,out)
FileUtils.cp(prior+".json",out+".json")
file="oauth_test_helper.rbs"
src=File.read(base+"/"+file)
raise unless Digest::SHA256.hexdigest(src)=="60f0f1ac672177a324db2862a18ed322b8901c7ed7b742e3b41e740aed8b6781"
if hold.empty?
  raise unless src.sub!("def self.included: (untyped base)","def self.included: (singleton(::ActiveSupport::TestCase) base)")
  RBS::Parser.parse_signature(src)
  File.write(out+"/"+file,src)
end
if ENV["HOST_EDGE"]=="1" && hold.empty?
  file="active_support/test_case.rbs"
  src=File.read(base+"/"+file)
  raise unless Digest::SHA256.hexdigest(src)=="887794fcc0bc77438c2795fba70c23a8651d1f49aa9919c22d8d5e6b0ee857c2"
  raise unless src.sub!("  include ::ClientMetadataDocumentTestHelper","  include ::OauthTestHelper\n  include ::ClientMetadataDocumentTestHelper")
  RBS::Parser.parse_signature(src)
  File.write(out+"/"+file,src)
end
sha=Dir.chdir(out){Digest::SHA256.hexdigest(Dir["**/*.rbs"].sort.map{|p|p+"\0"+Digest::SHA256.file(p).hexdigest}.join)}
File.write(out+".include.json",JSON.pretty_generate({pins:pins,sha:sha,order:order,needs:needs,hold:hold,
  edge:"Module#include -> included(self)",host:"ActiveSupport::TestCase",not_inferred:["teardown arguments","callback execution"],
  verified:false,rename:false}))
puts sha
