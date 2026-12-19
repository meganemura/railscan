# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "55a45d872a24090d6e1bcaa39330d4a5544a6608b8a7e1314ae3980523b85736"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "1d545581cbac1182812dee91afb239749a07a54c97f329d660ba0c8ed6b37a40"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
laws = {
  "stable"=>"closed scalar form inputs and dispatch, ordinary guards",
  "add"=>"ActiveModel::Errors#add normal result ActiveModel::Error",
  "regex"=>"Regexp.new or RegexpError; rescue returns add unless an earlier bare return",
  "mail"=>"ModMail.create_inviter_discussion! return 731 and plain writer RHS",
  "note"=>"ModNote.tattle_on_brigading! return 750",
  "user"=>"ordinary optional username parameter and User.username String or nil",
  "format"=>"html params[:to] String assignment or nil, JSON render String; no writer result substitution"
}
raise unless (cut-laws.keys).empty?
require_slot = {731=>"::ModMail",750=>"::ModNote"}
require_slot.each { |i,t| raise unless a.fetch(i).last == t }
rule = "#{__dir__}/ValidationPaths.lean"
log,ok = Open3.capture2e("lean","--run",rule)
raise log unless ok.success?
plans = JSON.parse(log.lines.last).map do |i,values|
  r = defs.fetch(i)
  markers = File.readlines("#{root}/#{r[:path]}").take(r[:node].location.start_line-1).map(&:strip)
  raise unless [nil,"public"].include?(markers.grep(/\A(private|protected|public)\z/).last)
  deps = ["stable"]
  deps << "add" if r[:body].include?("errors.add")
  deps << "regex" if [580,585].include?(i)
  deps << "mail" if [873,876].include?(i)
  deps << "note" if i == 876
  deps << "user" if [718,735,107].include?(i)
  deps << "format" if i == 107
  args = [718,735].include?(i) ? ["::String?"] : []
  raise unless r[:params].size == args.size
  types = args+[values.join(" | ")]
  if (cut & deps).empty?
    owner,side,name = r[:key]
    kind = r[:path].include?("/concerns/") ? "module" : "class"
    raise unless side == "instance"
    fragment << "#{kind} #{owner}\n  def #{name}: (#{args.join(", ")}) -> (#{types.last})\nend\n"
    r[:slots].zip(types).each do |s,t|
      raise if a[s[:index]].last
      a[s[:index]][1] = t
    end
  end
  {slot:i,key:r[:key],source:r[:body],deps:deps,types:types}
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
File.write("#{out}/validation.json",JSON.pretty_generate({held:{786=>"protected"},plans:plans,laws:laws,digest:digest,cut:cut,rule:Bridge133.sha(rule),stats:stats,log:log}))
p stats
