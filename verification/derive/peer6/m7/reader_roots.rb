require "digest"
require "json"
app,out=ARGV
manifest={}
JSON.load_file("#{out}/lobsters.json").each{|path,digest,_| manifest[path]=digest}
manifest.merge!("extras/utils.rb"=>"2d250e68e186a9d9a34ddd92f87502f94005831ec91476a8699d0fd18a8f0de4",
 "db/schema.rb"=>"4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
sources=manifest.to_h do |path,sha|
  src=File.read("#{app}/#{path}")
  raise path unless Digest::SHA256.hexdigest(src)==sha
  [path,src]
end
evidence={}
record=lambda do |key,path,*pieces|
  raise key if evidence.key?(key)
  path="app/#{path}.rb" unless manifest.key?(path)
  src=sources.fetch(path)
  evidence[key]={path:,sha:manifest.fetch(path),match:pieces.map do |part|
    at=src.index(part) or raise "#{path} #{part}"
    [src[0...at].count("\n")+1,part]
  end}
  key
end
fact=->(k,r){{fact:{key:k,rule:r}}}
gate=->(k,t){{gate:{key:k,child:t}}}
union=->(*xs){xs.reduce{|left,right|{join:{left:,right:}}}}
optional=->(k){union[fact[k,"text"],fact[k,"missing"]]}
roots={}
interval=record["interval","helpers/interval_helper",'param: "1w"','param: "#{dur}#{m[2]}"','intv = TIME_INTERVALS[m[2]]']
clock=record["ago","helpers/interval_helper","length[:dur].public_send(length[:intv].downcase).ago"]
roots[346]=gate[interval,fact[clock,"clock"]]
count=record["sql","models/comment","count(*) over (partition by comments.story_id) as thread_size"]
window=record["window","models/comment_vote_hydrator","(first&.story_id == story.id) ? first.thread_size : 0","StoryThreadWindow.new(self, from, size)"]
roots[566]=union[fact[count,"count"],fact[window,"zero"]]
period=record["period","controllers/mod/flagged_controller","FlaggedCommenters.new(params[:period])"]
days=[["controllers/users_controller","@interval"],["helpers/application_helper","interval"]].map do |path,var|
  record[path,path,"#{var} = time_interval(\"1m\")","FlaggedCommenters.new(#{var}[:param], 1.day)"]
end
roots[600]=union[optional[period],*days.map{|k|gate[k,fact[interval,"text"]]}]
default=record["minutes","models/flagged_commenters","cache_time = 30.minutes"]
roots[601]=union[*[default,*days].map{|k|fact[k,"duration"]}]
msg=record["message","controllers/messages_controller","recipient_username = params[:to]",":recipient_username, :subject", "@message.recipient.username : @message.author.username"]
schema=record["username","db/schema.rb",'create_table "users"','t.string "username", limit: 50']
roots[717]=union[optional[msg],optional[schema]]
search=record["search","controllers/search_controller","Search.new(search_params, @user)","Search.new({results_count: 0}, nil)"]
roots[824]=union[fact[search,"user"],fact[search,"missing"]]
reasons=sources.fetch("app/models/search.rb").scan(/return invalid\("[^"]*"\)/)
raise unless reasons.size==8
roots[826]=fact[record["messages","models/search",*reasons],"text"]
classes=sources.filter_map do |path,src|
  next unless src.include?("ShortId.new(self.class)")
  owner=src[/^class (\w+)/,1] or raise path
  [owner,record[owner,path,"ShortId.new(self.class)"]]
end.sort
raise unless classes.length==5
roots[846]=union[*classes.map{|owner,key|fact[key,{cls:{owner:"::#{owner}"}}]}]
relay=record["relay","models/short_id","self.klass = klass","CandidateId.new(klass)"]
roots[850]=gate[relay,roots[846]]
random=record["random","extras/utils.rb","def self.random_str(len)",'str = ""',"str += chr","    str\n  end"]
lower=record["downcase","models/short_id","Utils.random_str(6).downcase"]
roots[853]=gate[lower,fact[random,"text"]]
File.write("#{out}/roots.json",JSON.pretty_generate(roots.map{|index,term|{index:,term:}}))
File.write("#{out}/manifest_roots.json",JSON.pretty_generate(evidence))
File.write("#{out}/live.json",JSON.generate(evidence.keys))
