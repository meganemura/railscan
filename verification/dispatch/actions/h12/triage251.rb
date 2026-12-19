require "json"
require_relative "inputs238"
root=ARGV.fetch(0)
sources,_,holds,inputs=Inputs238.read(root,"verify230")
read=->(name){JSON.parse(File.read("#{root}/#{name}.json"))}
raise unless read.call("exit239")["inputs"]==inputs && read.call("page244")["inputs"]==inputs
permits=read.call("exit239").fetch("rows")
pages=read.call("page244").fetch("rows")
tails=read.call("tail234")
raise unless tails.fetch("inputs")==inputs
catalog={
  "::ApplicationController#set_traffic_style"=>["break","bare break contributes nil; early true and full iteration array"],
  "::Story#save_suggested_title_for_user!"=>["break","bare break contributes nil or full reverse_each array"],
  "::Mod::StoriesController#save_with_topic_changes"=>["literal","boolean243: false early return or handler and true tail"],
  "::MastodonApp#token_and_user_from_code"=>["json","json241: two default JSON values or nil/error"],
  "::CachePageJob#perform"=>["stdlib","cache245: pin FileUtils body, no noop; nullable list"],
  "::ShortId#generate"=>["accessors","classes229: String under closed id writers and standard candidate dispatch"],
  "::CommentsController#find_comment"=>["open","find with array and mutable user requires branch correlation"],
  "::ModNote.create_without_dupe!"=>["open","caller may supply non-user; early latest depends on association dispatch"],
  "::Comment#confidence_for"=>["open","numeric receiver and coercion closure not established"]
}
rows=holds.map do |key,before,after,trace|
  path,line,owner,name,single=key
  id=owner+(single ? "." : "#")+name
  site=->(r){!single && r.values_at("path","line","owner","name")==[path,line,owner,name]}
  kind,why=catalog.fetch(id,["open","requires exit and receiver proof; bot alone insufficient"])
  if (permit=permits.find(&site))
    kind,why=["permit",permit.fetch("needs")]
  elsif (page=pages.find(&site))
    kind,why=["pagination",page.fetch("needs")]
  elsif tails.fetch("eligible").include?(id)
    kind,why=["terminal",tails.fetch("proven").fetch(id).fetch("deps")]
  end
  {id:,key:,before:,after:,trace:,kind:,why:,source:Digest::SHA256.hexdigest(sources.fetch(path)),official:false}
end
raise unless rows.map{|r|r[:id]}.uniq.size==35
p rows.map{|r|r[:kind]}.tally
File.write("#{root}/triage251.json",JSON.pretty_generate({inputs:,rows:}))
