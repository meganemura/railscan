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
peer="tmp/send1602"
raise unless Digest::SHA256.file(peer+"/peer_transfer.rb").hexdigest=="a3af21cad9d6684df8309e776b813080556c2ca301abfb07c3de4ad283fbdcb7"
raise unless Digest::SHA256.file(peer+"/six92.json").hexdigest=="744eac6ab3ab44b5e488268a30abd581c7ea36c399ee50b49c7ac765337a3d75"
require File.expand_path(peer+"/peer_transfer.rb")
data=JSON.parse(File.read(peer+"/six92.json"))
data["rows"].select! { |r| r["key"].first=="HtmlScrubber" }
data["api"].select! { |k,_| k=="node_contract.rbs" }
raise unless data["rows"].size==4 && data["api"].size==1
raise unless system("git","-C",root,"diff","--quiet","HEAD")
raise if Dir[base+"/**/*.rbs"].any? { |file| File.read(file).include?("Nokogiri") }
if ENV["HOLD"]
  data["rows"].clear
  data["api"].clear
end
PeerTransfer.replay(data,full+"/facts.json",root,base,out)
FileUtils.mkdir_p(out)
Dir.children(base).each do |f|
  FileUtils.cp_r(base+"/"+f,out) unless File.exist?(out+"/"+f)
end
Dir[out+"/**/*.rbs"].each { |file| RBS::Parser.parse_signature(File.read(file)) }
