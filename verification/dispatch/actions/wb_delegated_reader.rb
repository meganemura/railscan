require "rbs"
require "json"
require "digest"
require "fileutils"
root,prior,out=ARGV
raise if File.exist?(out)
pins={"leaf"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca",
      "edit"=>"82d26a0e4fb2ebe256a8bde52595c42e2f8ab4de46fc0a052c514a0e7bc252b0",
      "leafable"=>"68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903"}
pins.each{|f,h|raise unless Digest::SHA256.file(root+"/app/models/"+f+".rb").hexdigest==h}
hold=ENV.fetch("HOLD","").split(",")
FileUtils.cp_r(prior,out)
FileUtils.cp(prior+".json",out+".json")
deps={}
%w[leaf edit].each do |name|
  deps[name]=[name,"targets","storage","assignment","lookup"]
  next if deps[name].intersect?(hold)
  file=out+"/"+name+".rbs"
  src=File.read(file)
  raise unless src.sub!(/^  def leafable: \(\) -> untyped$/,"  def leafable: () -> (::Page | ::Section | ::Picture)?")
  RBS::Parser.parse_signature(src)
  File.write(file,src)
end
raise unless (hold-deps.values.flatten).empty?
sha=Dir.chdir(out){Digest::SHA256.hexdigest(Dir["**/*.rbs"].sort.map{|p|p+"\0"+Digest::SHA256.file(p).hexdigest}.join)}
File.write(out+".readers.json",JSON.pretty_generate({pins:pins,dependencies:deps,hold:hold,sha:sha,
  assumes:["stored discriminator and cached assignment limited to declared targets","ordinary association dispatch"],
  unknown:"nil for missing association; declared list alone does not constrain writes",verified:false,rename:false}))
puts sha
