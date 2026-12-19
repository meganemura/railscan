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
def proof(base,file,pattern)
  lines=File.readlines(base+"/"+file+".rbs").grep(pattern)
  raise if lines.empty?
  Digest::SHA256.hexdigest(lines.join)
end
proofs={}
%w[session api_token oauth/access_token].each do |model|
  proofs[model]=proof(base,model,/def user: \(\) -> ::User\??$/)
end
proofs[:relation]=proof(base,"oauth/access_token",/forwards_to: .*find_active_by_raw_token.* -> \(::Oauth::AccessToken \| nil\)$/)
proofs[:api]=proof(base,"authentication/token_lookup",/def find_api_token_by_header: .* -> ::ApiToken\?$/)
proofs[:cookie]=proof(base,"authentication/session_lookup",/def find_session_by_cookie: .* -> \(::Session \| nil\)$/)
writes=[]
paths.grep(/\.rb$/).each do |path|
  File.readlines(root+"/"+path).each_with_index do |line,i|
    writes << [path,i+1] if line.match?(/@access_token_by_header\s*=|Current\.user\s*=[^=]/)
  end
end
raise unless writes.size==3
rules=[
 ["authentication/token_lookup","find_access_token_by_header","} -> untyped","} -> ::Oauth::AccessToken?",%w[cache relation expose]],
 ["active_storage_authorization","reader","} -> untyped","} -> ::User?",%w[cache relation api cookie association]],
 ["book/accessable/class_methods","accessable_or_published","?user: untyped","?user: ::User?",%w[current]],
 ["book/accessable","accessable?","?user: untyped","?user: ::User?",%w[current explicit cache relation api cookie association]],
 ["book/accessable","editable?","?user: untyped","?user: ::User?",%w[current explicit]],
 ["book/accessable","access_for","?user: untyped","?user: ::User?",%w[current explicit]]]
FileUtils.cp_r(base,out)
rules.each do |file,name,from,to,deps|
  next if hold.intersect?(deps)
  path=out+"/"+file+".rbs"
  rbs=File.read(path)
  raise unless rbs.sub!(/def #{Regexp.escape(name)}: .*$/){|s|s.sub(from,to) or raise}
  RBS::Parser.parse_signature(rbs)
  File.write(path,rbs)
end
File.write(out+".json",JSON.pretty_generate({boot:,proofs:,writes:,rules:,hold:,verified:false,rename:false,
  requires:["closed reviewed routes including fixtures and views, stable lookup","memo initially absent or only prior result including nil","Current reset nil or User through session/token writers","explicit user locals and fixtures User or nil","normal association returns User or nil"],
  unknown:"inner default rereads Current independently; non-null not established",
  invalidate:"regenerate on source boot or upstream proof change, HOLD rule dependencies"}))
