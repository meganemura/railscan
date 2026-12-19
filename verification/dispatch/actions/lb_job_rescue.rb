# Static, source-pinned propagation. No real service or target execution.
require "rbs"
require "digest"
require "json"
root,stage,out=ARGV
raise if File.exist?(out)
Dir.mkdir(out)
sha=->(path){Digest::SHA256.file(path).hexdigest}
source={
 "config/initializers/telebugs"=>"f9f23ca353c0223d8305ca95547bd20f938781b90fd4e38b6e077e87c096d783",
 "extras/pushover"=>"427c3a35ca38b2e2d87032a1f7c1d7204098dfdd06f7fbfeebadc5a3bc508c0b",
 "extras/sponge"=>"54d0301602dc988643b53c59937e6703a2a94cc6ed1e13f8acd67b0bc500a0a2",
 "app/models/user"=>"16190541aabeb5878a858240f672916995dc608d4d88dc4f23b75420e009c304",
 "app/jobs/notify_message_job"=>"bbf759e9663879005be67bb751dbdec9bf5dc12ca796e52b72bdcd82403437b9",
 "app/jobs/notify_mod_mail_message_job"=>"0a54150085fd508c7008c7bdb3d293cb6e849767d936efec0bbfad66134d4e4c"
}
source.each{|path,hash|raise path unless sha[File.join(root,path+".rb")]==hash}
held=ENV["HOLD"].to_s.split(",")
rows={}
texts={}
inputs={}
emit=lambda do |file,name,type,dependencies|
  lost=(dependencies & held) + dependencies.select{|key|rows[key] && !rows[key][:lost].empty?}
  rows[name]={file:,type:,dependencies:,lost:lost.uniq}
  path=File.join(stage,file+".rbs")
  inputs[file]=sha[path]
  s=texts[file] ||= File.read(path)
  pattern=/(  def #{Regexp.escape(name)}: .* -> )untyped$/
  raise name unless s.scan(pattern).one?
  s.sub!(pattern){$1+type} if lost.empty?
end
emit["telebugs","self.log","(true | nil)",%w[standard_info fallback_first_logger_or_empty]]
emit["telebugs","self.capture","(true | nil)",%w[self.log ordinary_capture_dispatch]]
response="(::Net::HTTPSuccess | true | nil)"
raise unless held.include?("finite_fetch") || File.read(File.join(stage,"sponge.rbs")).match?(/def fetch: .* -> ::Net::HTTPSuccess\?$/)
inputs["sponge"]=sha[File.join(stage,"sponge.rbs")]
emit["pushover","self.push",response,%w[self.capture finite_fetch no_override_push]]
emit["user","pushover!",response,%w[self.push standard_key_reader]]
%w[message mod_mail_message].each do |kind|
  emit["notify_"+kind+"_job","deliver_"+kind+"_notifications",response,["pushover!","current_job_entries",kind+"_recipient_is_user"]]
end
texts.each do |file,s|
  RBS::Parser.parse_signature(s)
  File.write(File.join(out,file+".rbs"),s)
end
File.write(out+".json",JSON.generate({source:,inputs:,rows:,held:,verified:false,rename:false}))
p rows.select{|_,r|r[:lost].empty?}.keys
