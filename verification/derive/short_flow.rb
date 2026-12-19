# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "50149b832a3960eb82ffce6e9e7f85c3b0d41a203cbc39db83aab82fcd382ec2"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "c57e954fa759a7a7d01bbbb1e43f3fd7a020c1fdaae92e42c03bbab1dfbf4756"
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
# Explicit sufficient domains, not closed-world claims.
inputs = {517=>"::User?",531=>"::User?",809=>"::Comment",898=>"::User?",916=>"::User?",
          941=>"::User?",1003=>"::User?",1112=>"::User"}
calls = files.flat_map do |f|
  File.readlines("#{root}/#{f}").each_with_index.filter_map do |line,n|
    next if line.strip.start_with?("def ")
    [f,n+1,line.strip] if line.match?(/is_disownable_by_user\?|disownable_by_user\?|show_score_to_user\?|is_unread\?|can_be_seen_by_user\?|user_can_filter\?|recently_invited_by\?|you_invited |comment_score_for_user|public_similar_stories/)
  end
end
inputs.each_key { |i| raise unless calls.any? { _1.last.include?("."+defs[i][:key].last) } }
sites = []
encode = lambda do |n|
  if n.slice == "can_invite?" && Prism::CallNode === n
    raise unless defs[1057][:key] == ["::User","instance","can_invite?"]
    return encode.call(defs[1057][:node].body.body.last)
  end
  case n
  when Prism::AndNode, Prism::OrNode
    { (Prism::AndNode === n ? :both : :either) => {x:encode.call(n.left),y:encode.call(n.right)} }
  when Prism::ParenthesesNode
    raise unless n.body.body.one?
    encode.call(n.body.body.first)
  else
    k = "unknown"
    if Prism::CallNode === n
      k = (n.safe_navigation? ? "safe/" : "")+n.name.to_s
    end
    k = "safe/is_moderator?" if n.slice == "user.try(:is_moderator?)"
    sites << [n.location.start_offset,n.slice,k]
    {leaf:{contract:k}}
  end
end
plans = [10,517,522,531,791,809,854,869,879,889,898,912,916,921,941,957,1003,1057,1058,1059,1077,1112].map do |i|
  r = defs.fetch(i)
  sites.clear
  exits = []
  r[:node].breadth_first_search do |n|
    exits << n.slice if Prism::ReturnNode === n
    false
  end
  # Early returns below are already within every successful bool/bool? bound.
  raise unless exits == {531=>["return true"],809=>["return false"]}.fetch(i,[])
  expr = encode.call(r[:node].body.body.last)
  {i:i,input:inputs[i],expr:expr,sites:sites.dup,source:r[:body],early:exits}
end
Dir.mkdir(out)
rule = "#{__dir__}/ShortCircuit.lean"
input = "#{out}/expr.json"
File.write(input,JSON.generate(plans.map { _1[:expr] }))
raise unless (cut - ["inputs"] - plans.flat_map { _1[:sites].map(&:last) }).empty?
log,ok = Open3.capture2("lean","--run",rule,input,*cut)
raise log unless ok.success?
outputs = JSON.parse(log.lines.last)
raise unless outputs.size == plans.size
plans.zip(outputs).each do |p,t|
  t = nil if p[:input] && cut.include?("inputs")
  p[:result] = t
  next unless t
  i = p[:i]
  if inputs[i] && !cut.include?("inputs")
    emit.call(i,[inputs[i],t],[])
  elsif defs[i][:params].empty?
    emit.call(i,[t],[])
  else
    raise if a[i].last
    a[i][1] = t
  end
end
stats = rows.map do |r|
  n = r[:slots].count { a[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:a.count(&:last),total:a.size,verified:[])
text = File.read("#{prior}/candidate.rbs")+fragment
RBS::Parser.parse_signature(text)
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/short.json",JSON.pretty_generate({plans:plans,calls:calls,digest:digest,stats:stats,rule:Bridge133.sha(rule),log:log,cut:cut}))
p stats
