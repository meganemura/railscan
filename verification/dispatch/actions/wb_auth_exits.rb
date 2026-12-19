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
auth=File.read(base+"/oauth/authorizations_controller.rbs")
raise unless auth.match?(/def refuse_authorization_request: .* -> \(::Integer \| ::String\)$/)
hash="::ActiveSupport::HashWithIndifferentAccess"
rules=[
 ["oauth/authorizations","authorization_request_params",hash,%w[permit merge]],
 ["oauth/clients","client_metadata",hash,%w[slice indifferent]],
 ["users","role_params","{ role: ::String }",%w[string_membership]],
 ["oauth/authorizations","validate_authorization_request","(::Integer | ::String | nil)",%w[refusal scope rescue]]]
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
rows=rules.map do |file,name,type,deps|
  path="app/controllers/"+file+"_controller.rb"
  parsed=Prism.parse_file(root+"/"+path)
  raise unless parsed.success?
  defs=parsed.value.statements.body.first.body.body.grep(Prism::DefNode).select{|m|m.name.to_s==name}
  raise unless defs.one?
  method=defs.first
  raise if method.breadth_first_search{|n|n.is_a?(Prism::ReturnNode)}
  target=out+"/"+file+"_controller.rbs"
  sig=File.read(target)
  lines=sig.lines.grep(/^  (?:private )?def #{name}: /)
  raise unless lines.one? && lines.first.end_with?(" -> untyped\n")
  if (deps & hold).empty?
    sig.sub!(lines.first,lines.first.sub(/untyped$/,type))
    RBS::Parser.parse_signature(sig)
    File.write(target,sig)
  end
  {path:,name:,type:,deps:,line:method.body.location.start_line}
end
File.write(out+".json",JSON.pretty_generate({boot:,rows:,hold:,verified:false,rename:false,
 assumptions:["standard Parameters.to_h and indifferent merge; header/body slice then with_indifferent_access",
 "ordinary incoming roles, String membership or fallback literal",
 "refusal returns redirect integer or rendered string even on rescued errors",
 "success modifier returns assigned scope string or nil; other raises propagate"]}))
