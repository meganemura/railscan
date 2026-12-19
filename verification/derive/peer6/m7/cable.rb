require_relative "mint_replay"
require "open3"
require "fileutils"
execdir,app,contract,prior,out=ARGV
require File.expand_path("witness",execdir)
pin(contract,"e26ad14063af912a62cbe4cf6304872021d44f0afaa745a2d7937ac36bc7700e")
pin("#{app}/app/controllers/concerns/authentication/session_lookup.rb","972b95b4cbe74908848890ce791cdf6dbb891f8b4320b6aabd2db7d42310f580")
sha="a935dff6495fbf3b78c9c154120f57c3edaa93beb3866d65487a83a54a7a7b2c"
src=pin("#{app}/app/channels/application_cable/connection.rb",sha)
defs={}
Inventory.walk(Prism.parse(src).value) do |d,owner,s|
  raise unless owner=="ApplicationCable::Connection" && !s && !d.parameters && !defs.key?(d.name)
  defs[d.name]=Lower.new(sha).expr(d.body)
end
pair={entry:defs.fetch(:connect),helper:defs.fetch(:find_verified_user),localKey:"verified_session",
  lhs:"#{sha}:173:211:current_user=:0",rhs:"#{sha}:193:211:find_verified_user:1",
  fetch:"#{sha}:292:314:find_session_by_cookie:0",reader:"#{sha}:325:346:user:1",
  reject:"#{sha}:370:400:reject_unauthorized_connection:2"}
Dir.mkdir(out)
file="#{out}/trees.json"
bad=JSON.parse(JSON.generate(pair))
bad["entry"]["node"]["xs"].first["node"]["op"]="call"
File.write(file,JSON.pretty_generate([pair,bad,pair.merge(reject:"unknown"),pair.merge(localKey:"other")]))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Cable.lean"),file)
puts log
raise unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true,false,false,false]
rows=JSON.parse(pin("#{prior}/decoded.json","0d5ccf656da47d532d0960246366d818f799005264470e186ba68a0797f41434"))
expected,decoded=JSON.parse(pin("#{prior}/certificate.json","46e0f38b48481a0f2011a7229d42da7d06518240a980507d33196ddc40c1ea10"))
raise unless rows[145].values_at("line","decoded")==[147,"::Session | nil"]
rules={91=>[147,:single_lookup,:user_optional,:reject],90=>[91,:dispatch,:frame]}
File.write("#{out}/ledger.json",JSON.pretty_generate({sha:sha,rules:rules,
  assumptions:["fixed boot and sites, permitted lookup yields Session on truthy path",
    "user association returns User or nil, standard rejection cannot return normally",
    "calls enter this helper at same heap, setter preserves nominal type"]}))
path="application_cable/connection.rbs"
FileUtils.cp_r("#{prior}/sig",out)
text=File.read("#{prior}/sig/#{path}")
rules.each_key do |i|
  row=rows.fetch(i-2)
  raise unless row["line"]==i && row["path"]==path && row["decoded"]=="untyped"
  name=row["key"][2]
  e=expected.fetch(rows.map{|r|r["key"].take(3)}.uniq.index(row["key"].take(3)))
  raise unless JSON.parse(e["key"])==[path,*row["key"].take(3)] && e["branches"]==["() ?{ (?) -> untyped } -> untyped"]
  old=e["branches"].first
  ty=old.sub(/untyped$/,"::User?")
  raise unless text.sub!("def #{name}: #{old}","def #{name}: #{ty}")
  e["branches"]=[ty]
  row.merge!("decoded"=>"::User?","type"=>"::User?","status"=>"fill")
end
File.write("#{out}/sig/#{path}",text)
decl=RBS::Parser.parse_signature(File.read("#{out}/sig/#{path}")).last.fetch(0)
raise unless decl.name.to_s=="::ApplicationCable::Connection"
decoded.each do |row|
  file,owner,kind,name=JSON.parse(row.fetch("key"))
  next unless file==path
  raise unless owner==decl.name.to_s && kind=="false"
  members=decl.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.name.to_s==name && m.kind==:instance}
  raise unless members.one?
  m=members.first
  row.merge!("visibility"=>m.visibility.to_s,"branches"=>m.overloads.map{|b|b.method_type.to_s})
end
raise unless expected==decoded
File.write("#{out}/certificate.json",JSON.generate([expected,decoded]))
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
p rows.group_by{|r|r["key"].take(3)}.values.map{|g|g.count{|r|r["type"].include?("untyped")}.then{|n|n==0 ? :full : n==g.size ? :missing : :partial}}.tally
