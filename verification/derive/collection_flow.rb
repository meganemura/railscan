# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "d1d7b9575162f6d0e818461d33864eaca1f00f65eeb18a7f4e85f8b81a82d5fc"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "aefce561075fb5308c13e9fba962429e1672378b3508bd789992dad492aa72e8"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
emit = lambda do |i,types,deps|
  next unless (deps & cut).empty?
  r = defs.fetch(i)
  owner,side,name = r[:key]
  raise unless r[:slots].size == types.size && r[:signature].all? { _1.first == "req" }
  decl = "class #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{types[0...-1].join(", ")}) -> (#{types.last})\nend\n"
  d = RBS::Parser.parse_signature(decl).last.first
  m = d.members.first
  f = m.overloads.first.method_type.type
  raise unless [d.name.to_s,m.kind.to_s,m.name.to_s] == r[:key] &&
    f.required_positionals.map { _1.type.to_s }+[f.return_type.to_s] == types
  r[:slots].zip(types).each do |s,t|
    raise if a[s[:index]].last
    a[s[:index]][1] = t
  end
  fragment << decl
end

# A location-scoped conditional contract, never inferred from a '?' suffix.
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
schema = "#{root}/db/schema.rb"
raise unless Bridge133.sha(schema) == "4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
raise unless File.read(schema).split('create_table "comments",').last.split("  end").first.include?('t.bigint "story_id", null: false')
raise unless defs[811][:body].include?(".group(:story_id)\n      .count\n      .tap { it.default = 0 }")
raise unless [693,695].all? { defs[_1][:body].include?(".parsed_links.each(&:save)") }
raise unless [533,953].all? { defs[_1][:body].include?("Link.new(") && defs[_1][:body].include?(".compact") }
sites = files.flat_map do |f|
  File.readlines("#{root}/#{f}").each_with_index.filter_map do |line,n|
    next unless line.match?(/@merged_stories =|\.unread_counts\(|\.vote_summary_for\(|Link\.recreate_from|@hider_count|@user = User.where|user = User.find_by\(session_token/)
    [f,n+1,line.strip]
  end
end
raise unless sites.count { _1.last.include?("@hider_count") } == 1 &&
  sites.any? { _1.last.include?(".unread_counts(@merged_stories)") } &&
  sites.any? { _1.last.include?(".vote_summary_for(@user)") }
args = {693=>["::Comment"],695=>["::Story"],811=>["::Array[::Story]"],966=>["::User?"]}
rule = "#{__dir__}/Collections.lean"
log,ok = Open3.capture2("lean","--run",rule,*cut)
raise log unless ok.success?
plans = JSON.parse(log.lines.last)
raise unless (cut - plans.flat_map { _1.last.first }).empty?
evidence = plans.map do |i,(deps,types)|
  raise unless !!types == (deps & cut).empty?
  emit.call(i,args.fetch(i,[])+[types.join(" | ")],deps) if types
  {index:i,key:defs[i][:key],source:defs[i][:body],deps:deps,types:types,args:args.fetch(i,[])}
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
File.write("#{out}/collections.json",JSON.pretty_generate({stats:stats,sites:sites,cut:cut,
  evidence:evidence,digest:digest,schema:Bridge133.sha(schema),rule:Bridge133.sha(rule),log:log}))
p stats
