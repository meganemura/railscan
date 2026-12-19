require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
raise unless File.read(root+"/Gemfile.lock").include?("    mocha (3.1.0)")
pins={"argument_iterator"=>"faf2a505a07f9a6eb792edceba202d2eea2c52522d6ff3828dfaf27ae73107af",
 "object_methods"=>"8bc48955d7650784a53e71d35c2aa1f4a6dd3a02e24887b91e59a44a6a25f921",
 "mock"=>"4552f1eb7b08e7cf51384553d55774a36cd60321075620ec4f4f72ec3c56c34f",
 "expectation"=>"5ff118ff24b82033cbe1ff074707923da03434e75b7995b0e048a4f5f7c87c81"}
def method_at(path,name)
  t=Prism.parse_file(path)
  raise unless t.success?
  t.value.breadth_first_search { |n| Prism::DefNode===n && n.name==name }
end
pins.each { |k,v| raise k unless Digest::SHA256.file("tmp/mocha1719/"+k+".rb").hexdigest==v }
stem="client_metadata_document_test_helper"
last=method_at(root+"/test/test_helpers/"+stem+".rb",:resolve_hosts_to).body.body.last
raise unless last.name==:returns && last.receiver.name==:stubs && Prism::SymbolNode===last.receiver.arguments.arguments.fetch(0)
trace={}
%w[object_methods mock].each do |k|
  body=method_at("tmp/mocha1719/"+k+".rb",:stubs).body.body
  block=body.find { |n| Prism::CallNode===n && n.name==:each }.block
  write=block.body.body.find { |n| Prism::LocalVariableWriteNode===n && n.name==:expectation }
  raise unless write.depth==1 && body.last.name==write.name && write.value.name==(k=="mock" ? :new : :stubs)
  trace[k]=[write.location.start_line,body.last.location.start_line]
end
raise unless Prism::SelfNode===method_at("tmp/mocha1719/expectation.rb",:returns).body.body.last
FileUtils.cp_r(base,out)
unless hold.any?
  file="/"+stem+".rbs"
  src=File.read(base+file)
  raise unless src.sub!(/(def resolve_hosts_to: .* -> )untyped$/) { $1+"::Mocha::Expectation" }
  decl="class ::Mocha::Expectation\nend\n"
  RBS::Parser.parse_signature(src)
  RBS::Parser.parse_signature(decl)
  File.write(out+file,src)
  File.write(out+"/expectation_name.rbs",decl)
end
File.write(out+".json",JSON.pretty_generate(boot:boot,pins:pins,site:last.location.start_line,trace:trace,held:hold,
  requires:["test phase ObjectMethods lookup and standard Mock, no overrides",
    "symbol enters non-hash iterator branch once at both levels; normal writes reach trailing reads",
    "returns preserves self; empty hash may leave nil, never generalize to all stubs"],verified:false,rename:false))
