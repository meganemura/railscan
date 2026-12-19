require "json"
require "digest"
require "fileutils"
require "rbs"
root,full,index,base,out=ARGV
raise if File.exist?(out)
facts=JSON.parse(File.read(full+"/facts.json"))
ledger=JSON.parse(File.read(index))
raise unless ledger["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
models=facts["models"].to_h { [_1["name"],_1] }
pins=%w[user user/role leaf leaf/editable account oauth/client].zip(%w[
32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3
dc275166c19a15444938fe90c21cc2dd6b661e2d2a9bb6a5282f7ed88c75266a
6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca
f4a1589e01e4eca54021c987a2d6801139aa61159fa5b07fb79861c91aa3e371
b9c2a1a362d066a43ac8fcc9cbe7a9c58b1439e28dc531b6c46dd635d17210dc
7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890]).to_h
pins.each do |file,sha|
  path="app/models/#{file}.rb"
  raise unless facts["inputs"]["files"][path]==sha && Digest::SHA256.file(root+"/"+path).hexdigest==sha
end
# Enum declarations are in the pinned sources. The boot records generated
# methods but not their enum origins. Require both, conditional on lookup.
pred=lambda do |host,name,owner|
  rows=models.fetch(host)["generated_methods"].select { _1["name"]==name && !_1["singleton"] }
  raise unless rows.one? && rows.first["parameters"]==[] && rows.first["visibility"]=="public"
  hosts=ledger["orders"].select { !_1["single"] && _1["chain"].include?(owner) }
  raise unless hosts.map { _1["host"] }==[host] && hosts.first["ok"]
  ["ActiveRecord::Enum",host+"#"+name,host+":lookup",owner]
end
role=pred.call("User","administrator?","User::Role")+pins.values_at("user","user/role")
trash=pred.call("Leaf","trashed?","Leaf::Editable")+pins.values_at("leaf","leaf/editable")
account=%w[outside_apps_any? outside_apps_verified?].flat_map { pred.call("Account",_1,"Account") }
client=[pins["oauth/client"],"Kernel#is_a?","Oauth::Client.trusted","Relation#exists?"]
raise unless File.read(base+"/user.rbs").include?("def editor_book_ids: () ?{ (?) -> untyped } -> ::Set[::Integer]")
raise unless File.read(base+"/oauth/client.rbs").include?("def self.trusted: (*untyped, **untyped) -> ::Oauth::Client::ActiveRecord_Relation")
plans={
 "can_administer?"=>[["user/role","user"],role],
 "editor_of?"=>[["user"],role+["User#editor_book_ids","Set#include?"]],
 "was_trashed?"=>[["leaf/editable"],trash+["previous_changes","Hash#include?"]],
 "verified_client_id?"=>[["oauth/client"],client],
 "allows_outside_app_client_id?"=>[["account"],client+account+[pins["account"],"Oauth::Client.verified_client_id?"]]
}
FileUtils.cp_r(base,out)
changes=plans.reject { |name,(_,ids)| ids.include?(ENV["REVOKE"]) || ENV["HOLD"].to_s.split(",").include?(name) }
changes.each do |name,(files,_)|
  files.each do |file|
    path=out+"/"+file+".rbs"
    text=File.read(path)
    methods=RBS::Parser.parse_signature(text).last.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
      .select { _1.name.to_s==name && _1.kind==(file=="oauth/client" ? :singleton : :instance) }
    raise name unless methods.one? && methods.first.overloads.one?
    loc=methods.first.overloads.first.method_type.type.return_type.location
    raise unless loc.source=="untyped"
    text[loc.start_pos...loc.end_pos]="bool"
    RBS::Parser.parse_signature(text)
    File.write(path,text)
  end
end
File.write(out+".json",JSON.pretty_generate({boot:ledger["boot"],plans:,changes:,type:"bool",
 held:{"allows_outside_app?"=>"open argument client.verified?"},verified:false,rename:false,
 assumes:["closed hosts and stable generated enum lookup","standard boolean API contracts and prior reader types","normal returns only"]}))
p changes.keys
