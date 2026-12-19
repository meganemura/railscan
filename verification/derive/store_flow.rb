# frozen_string_literal: true
require_relative "bridge133"
require_relative "owner_kinds"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "57bb1156aac050566f770647a46f3f922c55025aceaddc936d15d2ea5cdedf3e"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "00568985399b27f0c59576d61ae690f38a567d90c66c5ab2b7b364984f674788"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
schema = Bridge133.sha("#{root}/db/schema.rb")
raise unless schema == "4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
rule = "#{__dir__}/StoreFlow.lean"
log,ok = Open3.capture2e("lean","--run",rule)
raise log unless ok.success?
inc,fallback,yes = JSON.parse(log.lines.last).map { _1.join(" | ") }
laws = {
  "dispatch"=>"closed ordinary application calls, no reflective writes or execution of unused readthrough_cache",
  "key"=>"literal/interpolated keys, length guard raises or falls through",
  "counter"=>"SQLite bigint RETURNING after single upsert, no integer overflow, nullable old + delta, -1 or default 1",
  "cast"=>"bigint write accepts ordinary counts, nil and finite traffic Float, stored integer or NULL",
  "traffic"=>"TrafficHelper range and intensity under existing count and SQLite assumptions",
  "count"=>"association counts ungrouped, no overrides or added grouping in scope or caller",
  "active"=>"InactiveUser.inactive_user User; comment/story authors User or nil, logged-in Settings user",
  "pick"=>"existing value_for pick nullable integer; zero truthy",
  "depth"=>"parent depth is Integer, plus one or literal zero via plain assignment"
}
raise unless (cut-laws.keys).empty?
raise unless a[675].last == "::Integer?" && a[659].last == "::User" &&
  a[356].last == "::Float | ::Integer" && a[351].last == "[ ::Integer | nil, ::Integer | nil ]"
raise unless defs[1069][:body].scan(/\.count\b/).size == 4
scope = %w[user story comment].to_h do |model|
  text = File.read("#{root}/app/models/#{model}.rb")
  lines = text.lines.grep(/^  (?:default_scope|scope :(active|deleted|not_deleted|not_moderated),|has_many :(stories|comments),)/)
  raise if lines.any? { _1.match?(/default_scope|\bgroup\b/) }
  [model,lines]
end
plans = {}
add = lambda do |i,args,ret,local,via=[]|
  r = defs.fetch(i)
  owner,side,name = r[:key]
  deps = (["dispatch"]+local+via.flat_map { plans.fetch(_1)[:deps] }).uniq
  raise unless (deps-laws.keys).empty? && r[:signature].size == args.size
  if ret.is_a?(Integer)
    child = defs.fetch(ret)
    raise unless via.include?(ret) && r[:node].body.body.last.name.to_s == child[:key].last
    ret = plans.fetch(ret)[:types].last
  end
  plans[i] = {source:r[:body],key:r[:key],deps:deps,via:via,types:args+[ret]}
  next unless (deps & cut).empty?
  params = r[:signature].zip(args).map do |(kind,_),ty|
    raise unless %w[req opt].include?(kind)
    kind == "opt" ? "?#{ty}" : ty
  end
  kind = %w[::TrafficHelper ::InactiveUser].include?(owner) ? "module" : "class"
  fragment << "#{kind} #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{params.join(", ")}) -> (#{ret})\nend\n"
  r[:slots].zip(args+[ret]).each do |s,t|
    raise if a[s[:index]].last
    a[s[:index]][1] = t
  end
end
add.call(689,["::String"],"nil",%w[key])
add.call(684,%w[::String ::Integer],inc,%w[counter],[689])
add.call(681,%w[::String ::Integer],684,[],[684])
[526,934].each { add.call(_1,[],681,[],[681]) }
add.call(493,[],"::Integer",%w[depth],[684])
add.call(678,["::String","::Integer | ::Float | nil"],yes,%w[cast traffic count],[689])
add.call(352,[],678,[],[678])
add.call(357,[],fallback,%w[pick])
add.call(1069,[],678,[],[678])
add.call(536,[],1069,[],[1069])
add.call(665,["::User?"],1069,%w[active],[1069])
add.call(661,["::Comment | ::Story"],665,[],[665])
add.call(663,["::User"],665,[],[665])
Dir.mkdir(out)
stats = rows.map do |r|
  n = r[:slots].count { a[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:a.count(&:last),total:a.size,verified:[])
text = File.read("#{prior}/candidate.rbs")+fragment
text,owners = OwnerKinds.check(root,text,repair:true)
OwnerKinds.check(root,text)
File.write("#{out}/owners.json",JSON.generate(owners))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/store.json",JSON.pretty_generate({plans:plans,laws:laws,scope:scope,schema:schema,digest:digest,cut:cut,rule:Bridge133.sha(rule),stats:stats,log:log}))
p stats
