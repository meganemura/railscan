# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "4e6a1b2f9167454f67a400d67e8df31560c8bb8aa840be5cb72a15174d83f731"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "2eb9240e747c5d4fac09fb2825463acaf0073f2ceca4b5a83ad496375e5b201d"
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
  decl = "module #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{types[0...-1].join(", ")}) -> (#{types.last})\nend\n"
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
rule = "#{__dir__}/ViewFlow.lean"
log,ok = Open3.capture2("lean","--run",rule)
raise log unless ok.success? && !log.match?(/warning|sorryAx/)
laws = {
  "view"=>"ordinary view dispatch, viewer User or nil, no other callers or intervening writes",
  "show"=>"UsersController load_showing_user halts on nil before show",
  "threads"=>"CommentsController user_threads find_by! or viewer after redirect guard",
  "login"=>"InboxController require_logged_in_user before all",
  "partial"=>"HTML partial render returns String subtype, both guards may skip",
  "capture"=>"ActionView capture of nonblank concat link_to buffer returns String subtype",
  "range"=>"SQLite min/max on integral activity (no overflow), one row, low/high order",
  "activity"=>"SQLite count arithmetic stays integral, single row and column",
  "traffic"=>"cache_traffic! destructures range, closed callers, default dispatch",
  "sort"=>"nil/equal fallback 0.5, normal Float#round returns Integer, sort permutation"
}
deps = {315=>%w[view show threads login partial],364=>%w[view show capture],
  367=>%w[view show capture],351=>%w[range],353=>%w[activity],
  356=>%w[range activity traffic sort]}
raise unless (cut-laws.keys).empty?
plans = JSON.parse(log.lines.last).map do |i,types|
  r = defs.fetch(i)
  name = r[:key].last
  sites = files.flat_map do |path|
    File.readlines("#{root}/#{path}").each_with_index.filter_map do |line,k|
      [path,k+1,line.strip] if line.match?(/\b#{Regexp.escape(name)}\b/)
    end
  end
  if [364,367].include?(i)
    cap = r[:node].body.body.last
    raise unless cap.name == :capture && cap.block.body.body.first.slice.start_with?("concat link_to(")
  end
  emit.call(i,types,deps.fetch(i))
  {slot:i,source:r[:body],types:types,dependencies:deps[i],sites:sites}
end
raise unless plans.map { _1[:slot] }.sort == deps.keys.sort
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
File.write("#{out}/view.json",JSON.pretty_generate({stats:stats,plans:plans,cut:cut,
  rule:Bridge133.sha(rule),digest:digest,laws:laws,log:log}))
p stats
