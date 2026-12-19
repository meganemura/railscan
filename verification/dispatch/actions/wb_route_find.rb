require "json"
require "rbs"
require "digest"
require "fileutils"
root,full,base,audit,out=ARGV
raise if File.exist?(out)
boot = Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files = JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
files.each do |f,id|
  next unless f.start_with?("app/") && f.end_with?(".rb")
  raise f unless Digest::SHA256.file(root+"/"+f).hexdigest == id
end
routes = Digest::SHA256.file(root+"/config/routes.rb").hexdigest
raise unless routes=="c77d3a05fcb43218e8f0aaef3205d1f5c7cf6bbbe0bb3f52f411430515c0b15e"
rows = JSON.parse(File.read(audit)).fetch("rows").select { _1["status"]=="review" && _1["key"].last=="find" }
raise unless rows.size==5
plans = [
  ["users_controller","users_controller",49,"set_user","id","::User",[76],%w[update destroy]],
  ["user_scoped","concerns/user_scoped",10,"set_user","user_id","::User",[76,78,79,80],%w[profile api_tokens connected_apps]],
  ["accounts/outside_apps/trusts_controller","accounts/outside_apps/trusts_controller",18,"set_client","outside_app_id","::Oauth::Client",[31,33],%w[create destroy]]
]
revoke = ENV.fetch("REVOKE","").split
FileUtils.cp_r(base,out)
changes = []
plans.each do |stem,path,line,name,key,type,registration,actions|
  file = "app/controllers/#{path}.rb"
  hit = rows.select { _1["key"][0]==file && _1["key"][1]["line"]==line }
  raise file unless hit.one? && hit.first["result"]==type
  raise unless File.readlines(root+"/"+file)[line-1].include?(".find(params[:#{key}])")
  sig = "#{out}/#{stem}.rbs"
  src = File.read(sig)
  from = src.lines.grep(/^  private def #{name}: /)
  raise unless from.one? && from.first.end_with?(" -> untyped\n")
  reasons = revoke & [key,"routes","dispatch","scalar","no_overwrite"]
  changes << [stem,name,key,type,registration,actions,files.fetch(file),Digest::SHA256.hexdigest(src),reasons]
  next unless reasons.empty?
  src.sub!(from.first,from.first.sub(/ -> untyped$/, " -> "+type))
  RBS::Parser.parse_signature(src)
  File.write(sig,src)
end
File.write(out+".json",JSON.pretty_generate({boot:,routes:,changes:,rows:,verified:false,rename:false,
  assumes:["only specified routed callbacks, stable concern owners and finder dispatch",
    "ordinary segment is String and takes precedence over body/query, no later param mutation",
    "single key find accepts route string and returns one record on normal exit"],
  holds:["generated Integer id signature lacks route String; do not justify by first overload",
    "direct invocation or array key may return Array"]}))
