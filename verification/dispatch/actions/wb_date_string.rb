require "digest"
require "json"
require "fileutils"
require "rbs"
base,locked,out=ARGV
raise if File.exist?(out)
sources={"time_with_zone.rb"=>"b40e4e1b2bf1034bbd1ca257dff686118ff812494e7f82f163ac53fcdc06166a",
         "decoding.rb"=>"fa2bbafc07877c5472aa731bdd88347c8ee3252712f516476b8bfd87618cf8e9"}
sources.each{|p,s|raise p unless Digest::SHA256.file(File.join(locked,p)).hexdigest==s}
path="/active_support/time_with_zone.rbs"
s=File.read(base+path)
raise unless Digest::SHA256.hexdigest(s)=="57936739b14c1014da257ee954e5b97ac491c037711d26e8d0bf9a8072059265"
old="def to_s: () ?{ (untyped) -> untyped } -> untyped"
raise unless s.scan(old).one?
s.sub!(old,old.sub("} -> untyped","} -> ::String")) if ENV.fetch("HOLD","").empty?
RBS::Parser.parse_signature(s)
FileUtils.mkdir_p(out+"/active_support")
FileUtils.cp(base+"/embed_provider.rbs",out)
File.write(out+path,s)
File.write(out+".json",JSON.pretty_generate({sources:sources,hold:ENV.fetch("HOLD",""),
  rule:"transfer returns exact UTC Time by identity or Time.utc; both direct and getlocal exits use Time#to_s",
  requires:"pinned implementation, standard Time and lookup, no subclass interception, ordinary returns only",
  verified:false,rename:false}))
