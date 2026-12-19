require_relative "cache_store_paths"
root,prior,proof,facts,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(prior+"-methods.json"))
src=JSON.parse(File.read(proof))
raise unless data["boot"]==src["boot"] && Digest::SHA256.file(facts).hexdigest==data["boot"]
models=JSON.parse(File.read(facts)).fetch("models").to_h { [_1["name"],_1] }
user=models.fetch("User")
path="app/models/user.rb"
text=File.read("#{root}/#{path}")
names=%w[email_messages pushover_messages]
store=AssociationGuard.nodes(Prism.parse(text).value,Prism::CallNode).find { _1.name==:typed_store && _1.arguments.slice==":settings" }
raise unless store && store.block.parameters.slice=="|s|"
names.each do |name|
  raise unless user["accessors"].include?(name) && store.block.body.body.any? { _1.slice=="s.boolean :#{name}, default: false" }
end
plan=src["plans"].fetch(src["plans"].index { _1["change"].first.last=="deliver_message_notifications" })
raise unless plan["change"].last=="::Message" && !src["changes"].include?(plan["change"])
rel=models.fetch("Message")["associations"].find { _1["name"]=="recipient" && _1["model"]=="User" }
raise unless rel
ids=plan["ids"]+["generated predicates","Message#recipient","stable settings"]
changes=ids.include?(ENV["REVOKE"]) ? [] : [plan["change"]]
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,data["methods"].to_h { [_1["key"],_1] },changes)
unless changes.empty?
  file="user.rbs"
  sig=File.read("#{out}/#{file}")
  raise if names.any? { sig.include?("def #{_1}?:") }
  raise if sig.include?("GeneratedAttributeMethods")
  raise unless sig.sub!(/^class ::User < .*$/) { |line| line+"\n  include ::User::GeneratedAttributeMethods" }
  sig << "\nmodule ::User::GeneratedAttributeMethods\n"+names.map { "  def #{_1}?: () -> bool\n" }.join+"end\n"
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/#{file}",sig)
  data["signatures"][file]=Digest::SHA256.hexdigest(sig)
end
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plan:,changes:,ids:,names:,rel:,sha:Digest::SHA256.hexdigest(text),boot:data["boot"],verified:false,rename:false,
  assumptions:src["assumptions"]+["ordinary loaded model instance triggers attribute generation for boolean store keys; no collision or reload; normal recipient is User"]}))
p changes
