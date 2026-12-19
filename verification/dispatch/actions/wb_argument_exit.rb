require "json"
require "fileutils"
require "digest"
require "rbs"
root,full,index,base,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
pins={"oauth/scoped"=>"27308822b1faade4f9d91ae333a53496ef9cc4d5fd04e87111f072ecb38b1053",
 "oauth/device_grant"=>"8a675c2866ee162a4eead75d3d22d315e3bb05ba8804fbb75a9ee5b812b3fa52",
 "api_token"=>"b4c1825b4facd81d48c6e0d97b3907fb5126ea10e9e7d416522f6769924451f8"}
pins.each do |k,d|
  path="app/models/#{k}.rb"
  raise unless facts["inputs"]["files"][path]==d && Digest::SHA256.file(root+"/"+path).hexdigest==d
end
hosts=ledger["orders"].select { !_1["single"] && _1["chain"].include?("Oauth::Scoped") }
raise unless hosts.size==4 && hosts.all? { _1["ok"] }
readers=hosts.map do |h|
  m=facts["models"].find { _1["name"]==h["host"] }
  raise unless m["attributes"].one? { _1["name"]=="scope" && _1["reads"]=="::String" }
  h["host"]+"#scope: String or nil"
end
common=[pins["oauth/scoped"],"FULL literal String","unchanged scope binding"]
plans={
 "without_admin"=>["oauth/scoped/class_methods","(A | ::String)",common],
 "grantable_scope"=>["oauth/scoped/class_methods","(A | ::String)",common],
 "scope_without_admin"=>["oauth/scoped","::String?",common+readers+["self.class.without_admin"]],
 "approve!"=>["oauth/device_grant","bool",[pins["oauth/device_grant"],"where.update_all row count","Integer#==","approved local unchanged"]],
 "find_by_raw_token"=>["api_token","::ApiToken?",[pins["api_token"],"guard false nil","joins.merge retains receiver model","find_by"]]
}
changes=plans.reject { |k,(_,_,ids)| ids.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(k) }
FileUtils.cp_r(base,out)
changes.each do |name,(file,ret,_)|
  path=out+"/"+file+".rbs"
  text=File.read(path)
  defs=RBS::Parser.parse_signature(text).last.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
    .select { _1.name.to_s==name && _1.kind==(file=="api_token" ? :singleton : :instance) }
  raise name unless defs.one? && defs.first.overloads.one?
  method=defs.first.overloads.first.method_type
  loc=method.location
  raise unless method.type.return_type.to_s=="untyped"
  sig=loc.source.sub(/untyped\z/,ret)
  if file.end_with?("/class_methods")
    raise unless sig.sub!(/\A\(untyped scope/,"[A] (A scope")
  end
  text[loc.start_pos...loc.end_pos]=sig
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],plans:,changes:,verified:false,rename:false,
 assumes:["stable host set and ordinary Rails lookup","no external local rebinding, normal exits","no invariant on external scope values"]}))
p changes.keys
