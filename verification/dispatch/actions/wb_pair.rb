require "json"
require "digest"
require "fileutils"
require "rbs"
base,out=ARGV
raise if File.exist?(out)
raise unless Digest::SHA256.file(base+".json").hexdigest=="67f0009c2bbfcd38a00e518bdac431e383c6b3a7780b386f5ef5b95824569566"
j=JSON.parse(File.read(base+".json"))
src=File.read(base+"/embed_provider.rbs")
raise unless Digest::SHA256.hexdigest(src)=="fa27fc2b6a653b0ab7cc3fd7d12b50f87cda4f0d1a392ac3d004d95a7b729c03"
raise unless src.sub!("(untyped source)","([::String?, ::decoded_setting] source)")
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/embed_provider.rbs",src)
File.write(out+".json",JSON.pretty_generate(j.merge(pair:"closed edges 150/156, ordered ENV then account, fresh tuple, unchanged through comparison and unpack",raw:"independent of second type after normal arrival")))
