require "json"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
files=JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
pins={"app/controllers/concerns/authentication.rb"=>"49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755",
 "app/controllers/concerns/authentication/token_lookup.rb"=>"49126ec788f436f6dc1939bab2d4787e0eb0f5ed8d691296c018ba08e837d250",
 "app/models/oauth/scoped.rb"=>"27308822b1faade4f9d91ae333a53496ef9cc4d5fd04e87111f072ecb38b1053"}
pins.each { |p,h| raise p unless files[p]==h && Digest::SHA256.file(root+"/"+p).hexdigest==h }
src=File.read(base+"/authentication.rbs")
raise unless src.include?("def request_authentication: () ?{ (?) -> untyped } -> (::Integer | true)")
raise unless src.include?("def request_token_authentication: () ?{ (?) -> untyped } -> true")
# The assignment returns the RHS hash, possibly mutated by the cookie jar.
# Only require the fields preserved on normal exit, not exact equality of keys.
record="{ value: ::String, httponly: true, same_site: :lax }"
tag="::ActiveSupport::StringInquirer"
cookie=["assignment RHS","signed permanent jar preserves httponly and same_site; signed value String"]
inquiry=["standard inquiry","method_missing for session? and oauth_token? returns bool"]
both=inquiry+cookie+["ordinary private dispatch","empty branch returns nil"]
plans={
 "set_authenticated_by"=>[tag,inquiry],
 "authenticated_by"=>[tag,inquiry+["fresh inquiry slot; all writes keep class"]],
 "resume_token"=>[tag+"?",inquiry+["ordinary private dispatch"]],
 "resume_token_access"=>[tag+"?",inquiry+["ordinary private dispatch"]],
 "set_authentication_cookie"=>[record,cookie],
 "authenticated_as"=>[record,cookie+["ordinary private dispatch"]],
 "resume_session"=>[record,cookie+["ordinary private dispatch"]],
 "restore_authentication"=>["(#{tag} | #{record} | nil)",both],
 "require_authentication"=>["(#{tag} | #{record} | ::Integer | true)",both+["request_authentication contract"]],
 "resume_authentication"=>["(#{tag} | #{record} | true | nil)",both+["request_token_authentication contract"]]
}
changes={}
plans.each do |name,(type,deps)|
  next if deps.include?(ENV["REVOKE"])
  row=src.lines.select { _1.start_with?("  private def #{name}:") }
  raise name unless row.one? && row.first.end_with?(" -> untyped\n")
  src.sub!(row.first,row.first.sub(/ -> untyped$/, " -> "+type))
  changes[name]=[type,deps]
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+"/authentication.rbs",src)
if changes.values.any? { _1.first.include?(tag) }
  decl="class #{tag} < ::String\n  def session?: () -> bool\n  def oauth_token?: () -> bool\nend\n"
  file=out+"/_inquiry_contract.rbs"
  raise if File.exist?(file)
  RBS::Parser.parse_signature(decl)
  File.write(file,decl)
end
File.write(out+".json",JSON.generate({boot:,pins:,changes:,verified:false,rename:false,
 assumptions:["Rails inquiry class contract only on this overlay","no mutation invalidating required hash fields"]}))
p changes.keys
