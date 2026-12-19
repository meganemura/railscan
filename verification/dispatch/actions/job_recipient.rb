require_relative "cache_store_paths"
root,prior,proof,facts,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(prior+"-methods.json"))
src=JSON.parse(File.read(proof))
raise unless data["boot"]==src["boot"] && Digest::SHA256.file(facts).hexdigest==data["boot"]
models=JSON.parse(File.read(facts)).fetch("models").to_h { [_1["name"],_1] }
plan=src.fetch("plans").find { _1["change"].first.last=="deliver_mod_mail_message_notifications" }
key,_,type=plan.fetch("change")
raise unless type=="::ModMailMessage" && src["changes"].include?(plan["change"]) && plan["incoming"].size==1
path,sha=plan["incoming"].first.last
raise unless Digest::SHA256.file("#{root}/#{path}").hexdigest==sha && sha=="0a54150085fd508c7008c7bdb3d293cb6e849767d936efec0bbfad66134d4e4c"
links=[%w[ModMailMessage mod_mail ModMail belongs_to],%w[ModMail recipients User has_many]].map do |owner,name,target,macro|
  rows=models.fetch(owner)["associations"].select { _1["name"]==name }
  raise unless rows.size==1 && rows.first.values_at("model","macro","extensions")==[target,macro,[]]
  rows.first
end
raise unless File.read("#{prior}/user.rbs").include?("def pushover_messages?: () -> bool")
ids=plan["ids"]+%w[ModMailMessage#mod_mail ModMail#recipients CollectionProxy#each]+["generated predicates"]
changes=ids.include?(ENV["REVOKE"]) ? [] : [[key,"recipient","::User"]]
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,data["methods"].to_h { [_1["key"],_1] },changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plan:,changes:,ids:,links:,boot:data["boot"],verified:false,rename:false,
  assumptions:src["assumptions"]+JSON.parse(File.read(prior+".json"))["assumptions"]+["held belongs_to yields declared model or nil; nil cannot reach nested each; stable through association and ordinary collection yields"]}))
p changes
