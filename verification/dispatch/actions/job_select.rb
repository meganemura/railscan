require_relative "cache_store_paths"
root,prior,facts,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(prior+"-methods.json"))
source=JSON.parse(File.read(prior+".json"))
raise unless data["boot"]==source["boot"] && source["boot"]==Digest::SHA256.file(facts).hexdigest
models=JSON.parse(File.read(facts))["models"].to_h { [_1["name"],_1] }
table=data["methods"].to_h { [_1["key"],_1] }
plans=[]
# Frozen counterexample/projection: replay only on the two inspected select sites.
source["plans"].each do |plan|
  key,param,type=plan["change"]
  next unless source["changes"].include?(plan["change"]) && type=="::Comment" && key.last=="notify_once"
  calls=plan.fetch("incoming")
  raise unless calls.map { _1.last[2]["line"] }.sort==[26,68]
  path,sha=calls.first.last
  raise unless sha=="0518a5308eb68d3dffe97da2f89ec2c7ded4f0c26e1da233d365bda6dfe7da5a"
  raise unless calls.all? { _1.last.first(2)==[path,sha] } && Digest::SHA256.file("#{root}/#{path}").hexdigest==sha
  links=[%w[Comment story Story],%w[Story user User],%w[Comment parent_comment Comment],%w[Comment user User],%w[User notifications Notification]].map do |owner,name,target|
    matches=models.fetch(owner)["associations"].select { _1["name"]==name && _1["model"]==target }
    raise unless matches.size==1
    [owner,matches.first]
  end
  raise unless source["changes"].include?([[key.first,false,"users_following_thread"],"comment",type])
  ids=plan["ids"]+%w[User.active where.to_a Set#select Array#select stable_readers try guarded_parent]
  ids+=links.take(4).map { |owner,a| "#{owner}##{a['name']}" }
  witness={calls:,links:,insertions:[53,60],guards:[52,57,58],mentions:23}
  plans << witness.merge(change:[key,"user","::User"],ids:)
  plans << witness.merge(change:[key,nil,"bool"],ids:ids+%w[User#notifications create persisted? RecordNotUnique])
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
  assumptions:source["assumptions"]+["held links conditional on ordinary association targets or nil; repeated story.user stable after successful id; parent try result truthy; no set mutation or scope override","persisted? returns boolean and RecordNotUnique returns false"]}))
p changes
