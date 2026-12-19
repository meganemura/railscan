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
auth=File.readlines(base+"/authentication.rbs").grep(/^  private def require_authentication:/)
raise unless auth.one? && auth.first.include?("::ActiveSupport::StringInquirer")
type=auth.first.split(" } -> ").last.strip
raise if type.include?("untyped")
counts="::Hash[::Integer, ::Integer]"
client=File.read(base+"/oauth/client.rbs")
raise unless client.lines.any?{|s|s.include?("forwards_to: ::Oauth::Client.connected_user_counts") && s.end_with?(" -> #{counts}\n")}
rules=[
 ["accounts/outside_apps","index",counts,%w[relation count]],
 ["action_text/markdown/uploads","redirect_to_attachment_path","true",%w[current head]],
 ["action_text/markdown/uploads","show","true",%w[current head private]],
 ["books","ensure_index_is_not_empty",type+"?",%w[auth]],
 ["accounts/custom_styles","account_params","::ActionController::Parameters",%w[standard_params permit]]]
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
  {path:,name:,type:,deps:,line:method.body.body.last.location.start_line}
end
File.write(out+".json",JSON.pretty_generate({boot:,rows:,hold:,verified:false,rename:false,
  assumptions:["stable relation forwarding to grouped count with integer keys",
    "normal CurrentAttributes.set returns block value; head true; direct private lookup",
    "authentication method inherited without override; skipped guard returns nil",
    "ordinary nested parameters only; missing raises; successful permit on Parameters"]}))
