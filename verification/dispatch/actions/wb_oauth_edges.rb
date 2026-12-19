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
sites=[]
paths.grep(/^app\/.*\.rb$/).each do |p|
  File.foreach(root+"/"+p).with_index(1){|l,i| sites << [p,i,$1] if l =~ /\b(token_response|refuse_unusable_client|redirect_to_client|refuse_authorization_request)\b/}
end
client=File.read(base+"/oauth/client.rbs")
raise unless client.include?("include ::Oauth::Client::MetadataDocument") && client.include?("extend ::Oauth::Client::MetadataDocument::ClassMethods")
raise unless File.read(base+"/oauth/device_grant/redemption.rbs").include?("[::Oauth::AccessToken, ::Oauth::RefreshToken]?")
rules=[
 ["client/metadata_document","refresh_metadata_document",nil,"(self | ::Oauth::Client | nil)",%w[host cache rescue]],
 ["client/metadata_document/class_methods","resolve",nil,"::Oauth::Client?",%w[host cache rescue find]],
 ["authorizations_controller","refuse_unusable_client","client","::Oauth::Client?",%w[host cache rescue find private]],
 ["authorizations_controller","refuse_authorization_request","response_params","::Hash[::Symbol, ::String | ::Symbol]",%w[private error]],
 ["authorizations_controller","redirect_to_client","response_params","::Hash[::Symbol, ::String | ::Symbol | nil]",%w[private error raw]],
 ["tokens_controller","token_response","access_token","::Oauth::AccessToken?",%w[private tuples rotation]],
 ["tokens_controller","token_response","refresh_token","::Oauth::RefreshToken?",%w[private tuples rotation]]]
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
rules.each do |file,name,param,type,deps|
  next unless (deps & hold).empty?
  path=out+"/oauth/"+file+".rbs"
  sig=File.read(path)
  rows=sig.lines.grep(/^  (?:private )?def #{name}: /)
  raise unless rows.one?
  row=rows.first.dup
  raise unless param ? row.sub!("untyped "+param,type+" "+param) : row.sub!(/untyped$/,type)
  sig.sub!(rows.first,row)
  RBS::Parser.parse_signature(sig)
  File.write(path,sig)
end
File.write(out+".json",JSON.pretty_generate({boot:,sites:,rules:,hold:,verified:false,rename:false,
 assumptions:["single concern host and stable class lookup; failed refresh and missing client may return nil",
 "closed private call sites; positional symbol hashes include error symbols and optional raw code",
 "redemption tuples and rotation contracts stable; swallowed rollback can yield nil on destructuring"]}))
p sites.map{|_,i,n|[i,n]}
