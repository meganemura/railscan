require "json"
require "fileutils"
require "rbs"
require "digest"
root,full,index,base,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
pins=%w[access_token client/metadata_document device_grant device_grant/redemption refresh_token/rotation scoped].zip(%w[
697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef
53d64cf64db7b83c10ead153320f1b510dcc998ab2b285428d4bcc50b1c9b810
8a675c2866ee162a4eead75d3d22d315e3bb05ba8804fbb75a9ee5b812b3fa52
2c522894ff48067a632a0cfd52544a94106d92c0f47a4b3d43080f6d2ade4395
d8ed546800a5baf5c32cbaca3cb38c2d71d819384476336affe0bba148a84f70
27308822b1faade4f9d91ae333a53496ef9cc4d5fd04e87111f072ecb38b1053]).to_h
pins.each do |k,d|
  path="app/models/oauth/#{k}.rb"
  raise unless facts["inputs"]["files"][path]==d && Digest::SHA256.file(root+"/"+path).hexdigest==d
end
plans={}
[
 ["access_token","expires_in","AccessToken","expires_at",nil,["Time.current","TimeWithZone#-","Float#to_i"]],
 ["client/metadata_document","metadata_fresh?","Client","metadata_expires_at","MetadataDocument",["metadata_document? bool","TimeWithZone#future?"]],
 ["device_grant/redemption","polled_too_fast?","DeviceGrant","last_polled_at","Redemption",["Duration#ago","TimeWithZone#>"]],
 ["refresh_token/rotation","within_grace_window?","RefreshToken","rotated_at","Rotation",["rotated? bool","Duration#ago","TimeWithZone#>"]]
].each do |file,name,model,field,concern,deps|
  host="Oauth::"+model
  owner=concern ? host+"::"+concern : host
  orders=ledger["orders"].select { !_1["single"] && _1["chain"].include?(owner) }
  raise host unless orders.one? && orders.first["host"]==host && orders.first["ok"]
  attr=facts["models"].find { _1["name"]==host }["attributes"].find { _1["name"]==field }
  raise field unless attr["reads"]=="::ActiveSupport::TimeWithZone"
  plans[name]=[file,concern ? "bool" : "::Integer",[pins[file],host+":lookup",field,"TimeWithZone reader",*deps]]
end
plans["generate_code"]=["device_grant","::String",[pins["device_grant"],"Integer#times","Enumerator#map","Array#join"]]
plans["normalize_scope"]=["scoped/class_methods","::String",[pins["scoped"],"Kernel#raise never returns","READ FULL ADMIN literal bindings"]]
changes=plans.reject { |name,(_,_,ids)| ids.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(name) }
FileUtils.cp_r(base,out)
changes.each do |name,(file,type,_)|
  path=out+"/oauth/"+file+".rbs"
  text=File.read(path)
  defs=RBS::Parser.parse_signature(text).last.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s==name && (name!="generate_code" || _1.kind==:singleton) }
  raise name unless defs.one? && defs.first.overloads.one?
  loc=defs.first.overloads.first.method_type.type.return_type.location
  raise name unless loc.source=="untyped"
  text[loc.start_pos...loc.end_pos]=type
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],plans:,changes:,verified:false,rename:false,
 assumes:["stable generated readers and predicates, standard time and duration operations","closed host set and normal exits, nil time sends raise"]}))
p changes.keys
