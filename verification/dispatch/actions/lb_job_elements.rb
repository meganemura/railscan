require "rbs"
require "json"
require "digest"
root,report,base,out=ARGV
sha=->(p){Digest::SHA256.file(p).hexdigest}
path="app/jobs/notify_comment_job.rb"
raise unless sha[File.join(root,path)]=="0518a5308eb68d3dffe97da2f89ec2c7ded4f0c26e1da233d365bda6dfe7da5a"
file=JSON.parse(File.read(report))["files"].find{|f|f["path"]==path}
raise unless file["status"]=="typed" && file["unchecked"]==[]
check=lambda do |at,name,targets|
  raise unless file["calls"].any?{|c|c["start"]["line"]==at && c["method_name"]==name && c["kind"]=="typed" && c["method_decls"]==targets}
end
check[23,"to_a",["::User::ActiveRecord_Relation#to_a"]]
check[53,"user",["::Story#user"]]
check[57,"parent_comment",["::Comment#parent_comment"]]
check[57,"try",["::ActiveSupport::Tryable#try","::NilClass#try"]]
[53,60].each{|n|check[n,"<<",["::Set#<<"]]}
[26,68].each{|n|check[n,"notify_once",["::NotifyCommentJob#notify_once"]]}
text=File.read(base)
raise unless text.include?("def perform: (*::Comment comments)") && text.include?("def notify_once: (untyped user, ::Comment comment)")
hold=ENV["HOLD"].to_s.split(",")
set=%w[story_user parent_try_user no_alias_write standard_set]
mention=%w[relation_to_a]
reply=set+%w[standard_select]
both=reply+mention+%w[complete_notify_entries]
edits=[]
apply=lambda do |name,pattern,type,deps|
  next unless (deps & hold).empty?
  raise name unless text.sub!(pattern){$1+type}
  edits<<{name:,type:,deps:}
end
apply["set",/(def users_following_thread: .* -> )::Set\[untyped\]$/,"::Set[::User]",set]
apply["reply",/(def deliver_reply_notifications: .* -> )::Array\[untyped\]$/,"::Array[::User]",reply+%w[filter_each_no_escape]]
apply["mention",/(def deliver_mention_notifications: .* -> )untyped$/,"::Array[::User]",mention+%w[filter_each_no_escape]]
apply["deliver",/(def deliver_comment_notifications: .* -> )untyped$/,"::Array[::User]",mention+%w[filter_each_no_escape stable_forward]]
apply["notify_user",/(def notify_once: \()untyped/,"::User",both]
apply["notify_result",/(def notify_once: .* -> )untyped$/,"bool",both+%w[single_create persisted_bool record_not_unique]]
RBS::Parser.parse_signature(text)
File.write(out,text)
File.write(out+".json",JSON.generate({edits:,held:hold,inputs:[root+"/"+path,report,base].map{|p|sha[p]},requires:"complete job chain and current entries",verified:false,rename:false}))
p edits.map{|x|x[:name]}
