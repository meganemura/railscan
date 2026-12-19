# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "5062065c0eaad1a62bb744117d2fa4acfbe5328b103575e1927411f27b29493e"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "aca24d612285f70fdb2593642bbcbeaff6f90f497de30a5a57921f06a6405468"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
lb = cut.shift
external = {
  "extras/routes.rb"=>"d8bfa398dce807b8bebac64825b1231235505ef33e900d2e47115a28503080dd",
  "extras/utils.rb"=>"2d250e68e186a9d9a34ddd92f87502f94005831ec91476a8699d0fd18a8f0de4",
  "config/initializers/telebugs.rb"=>"f9f23ca353c0223d8305ca95547bd20f938781b90fd4e38b6e077e87c096d783",
  "db/schema.rb"=>"4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
}
external.each { |file,sha| raise unless Bridge133.sha("#{lb}/#{file}") == sha }
raise unless defs[1031][:body].include?("next story.save! unless story.subhead?")
raise unless defs[1119][:params].last(2) == ["at: Time.current","reason: nil"]
inputs = {
  548=>%w[::String ::String],550=>["::Array[::String]"],
  1019=>["::Story"],1031=>["::Story"],
  1119=>["::User","::String?","::String","::User","::Time | ::ActiveSupport::TimeWithZone","nil"]
}
via = {871=>[550],1019=>[550],1031=>[1019],1061=>[1088]}
extra = {548=>%w[routes],550=>%w[short_id],1019=>%w[stories],1031=>%w[stories],
  1119=>%w[settings]}
laws = {
  "dispatch"=>"pinned closed application calls, stable dispatch, synchronous completion",
  "routes"=>"CommentsController redirect_from_short_id scalar path id and Routes.comment_target_path",
  "rename"=>"File.rename returns Integer, normal ensure rm_f does not replace result",
  "logger"=>"SystemCallError recovered via Telebugs.capture then logger true or nil",
  "short_id"=>"Comment.short_id non-null String, pluck for delete in Story and Topic",
  "rm_f"=>"FileUtils.rm_f(list) default noop false returns normalized path list via each",
  "stories"=>"merge/unmerge with Story and splatted stories, ordinary mod controller route",
  "settings"=>"SettingsController update after validation; User actor, previous nullable username, current String, at/reason default time/nil only. No migration callers",
  "guard"=>"ordinary skipped arm nil",
  "next"=>"next exits the transaction block with its operand",
  "transaction"=>"normal block value or swallowed rollback nil, no nonlocal return",
  "save!"=>"Story#save! returns true or nil on swallowed rollback",
  "create!"=>"Username.create! single hash returns instance",
  "assignment"=>"ordinary direct writer syntax yields RHS, not public_send",
  "random_str"=>"Utils.random_str builds String by concatenation",
  "regexp"=>"VALID_USERNAME.to_s, gsub, sub and String +"
}
raise unless (cut-laws.keys).empty?
rule = "#{__dir__}/BlockNext.lean"
log,ok = Open3.capture2e("lean","--run",rule)
raise log unless ok.success?
all = JSON.parse(log.lines.last).to_h
deps = lambda do |i|
  (["dispatch"]+all.fetch(i).first+extra.fetch(i,[])+via.fetch(i,[]).flat_map { deps.call(_1) }).uniq
end
plans = all.map do |i,(_,values)|
  r = defs.fetch(i)
  args = inputs.fetch(i,[])
  raise unless r[:signature].size == args.size
  params = r[:signature].zip(args).map do |(kind,key),t|
    case kind
    when "req" then t
    when "rest" then "*#{t}"
    when "keyreq" then "#{key}: #{t}"
    when "key" then "?#{key}: #{t}"
    else raise kind
    end
  end
  owner,side,name = r[:key]
  types = args+[values.join(" | ")]
  required = deps.call(i)
  raise unless (required-laws.keys).empty?
  if (required & cut).empty?
    fragment << "class #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{params.join(", ")}) -> (#{types.last})\nend\n"
    r[:slots].zip(types).each do |s,t|
      raise if a[s[:index]].last
      a[s[:index]][1] = t
    end
  end
  {slot:i,source:r[:body],key:r[:key],types:types,deps:required,via:via.fetch(i,[])}
end
Dir.mkdir(out)
stats = rows.map do |r|
  n = r[:slots].count { a[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:a.count(&:last),total:a.size,verified:[])
text = File.read("#{prior}/candidate.rbs")+fragment
RBS::Parser.parse_signature(text)
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/next.json",JSON.pretty_generate({plans:plans,laws:laws,external:external,digest:digest,cut:cut,rule:Bridge133.sha(rule),stats:stats,log:log}))
p stats
