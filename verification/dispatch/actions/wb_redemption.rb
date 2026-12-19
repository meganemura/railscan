require "rbs"
require "json"
require "fileutils"
require "digest"
root,full,index,base,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
token="oauth/refresh_token"
host="oauth/authorization_code"
mod=host+"/redemption"
pins={token=>"57bde4111a429e25cf5c6ad3ea92c925f33b59ef5b78bc1c74ce6521aaa53f88",
 mod=>"2e44db437195af2cbc9cb65618785dc43b1834fb6eaeb6797fff05cfb4d4f0a7"}
pins.each do |k,d|
  path="app/models/#{k}.rb"
  raise unless facts["inputs"]["files"][path]==d && Digest::SHA256.file(root+"/"+path).hexdigest==d
end
[[false,"Oauth::AuthorizationCode::Redemption","Oauth::AuthorizationCode"],
 [false,"Oauth::RefreshToken","Oauth::RefreshToken"],[true,"Oauth::RefreshToken","Oauth::RefreshToken"]].each do |single,owner,receiver|
  rows=ledger["orders"].select { _1["single"]==single && _1["chain"].include?(owner) }
  raise unless rows.one? && rows.first["host"]==receiver && rows.first["ok"]
end
pair="[::Oauth::AccessToken, ::Oauth::RefreshToken]"
mint="private def mint_tokens: () ?{ (?) -> untyped } -> #{pair}?"
bulk="def self.revoke_families: (untyped family_ids) ?{ (?) -> untyped } -> ::Integer"
{mod=>mint,token=>bulk}.each do |file,sig|
  raise unless File.readlines(base+"/"+file+".rbs").one? { _1.strip==sig }
end
abort_path=[pins[mod],"reload and possible revoke precede unconditional Kernel#raise","private refuse_reuse stable"]
plans={
 "refuse_reuse"=>[[mod],"bot",abort_path],
 "redeem!"=>[[mod,host],pair,abort_path+[mint,"mint_tokens || refuse_reuse"]],
 "revoke_family"=>[[token],"::Integer",[pins[token],bulk,"self.class exact RefreshToken"]]
}
raise if ENV["HOLD"].to_s.split(",").include?("refuse_reuse") && !ENV["HOLD"].split(",").include?("redeem!")
changes=plans.reject { |k,(_,_,ids)| ids.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(k) }
FileUtils.cp_r(base,out)
changes.each do |name,(files,type,_)|
  files.each do |file|
    path=out+"/"+file+".rbs"
    text=File.read(path)
    defs=RBS::Parser.parse_signature(text).last.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
      .select { _1.kind==:instance && _1.name.to_s==name }
    raise name unless defs.one? && defs.first.overloads.one?
    loc=defs.first.overloads.first.method_type.type.return_type.location
    raise unless loc.source=="untyped"
    text[loc.start_pos...loc.end_pos]=type
    RBS::Parser.parse_signature(text)
    File.write(path,text)
  end
end
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],plans:,changes:,verified:false,rename:false,
 assumes:["ordinary Rails and core methods, closed host set, stable dispatch, normal exits only"]}))
p changes.keys
