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
source=Digest::SHA256.file(ARGV.fetch(4)).hexdigest
raise unless source=="e26ad14063af912a62cbe4cf6304872021d44f0afaa745a2d7937ac36bc7700e"
raise unless File.read(root+"/Gemfile.lock").include?("439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7")
raise unless File.read(base+"/authentication/session_lookup.rbs").match?(/def find_session_by_cookie: .* -> \(::Session \| nil\)$/)
raise unless File.read(base+"/session.rbs").include?("def user: () -> ::User")
FileUtils.cp_r(base,out)
path=out+"/application_cable/connection.rbs"
rbs=File.read(path)
deps={"find_verified_user"=>%w[lookup reject association],"connect"=>%w[lookup reject association assignment]}
deps.each do |name,needs|
  next if hold.intersect?(needs)
  raise unless rbs.sub!(/def #{name}: .*$/){|s| s.sub("} -> untyped","} -> ::User?") or raise}
end
RBS::Parser.parse_signature(rbs)
File.write(path,rbs)
File.write(out+".json",JSON.pretty_generate({boot:,source:,deps:,hold:,verified:false,rename:false,
  requires:["pinned connection entry, stable session lookup and rejection dispatch","normal user association User or nil","Ruby setter expression yields RHS on normal return"],
  invalidate:"recheck boot, source and gem digest; HOLD any dependency"}))
