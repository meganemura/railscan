# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "2cc5ec3ecfa84bbcb7dea03a1c68e9edb4690d1e90d34b517d849739fa9b10a8"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "1647314cf0ccf1441a699499144ff529375c3c1e37881e7fe1018405f1658637"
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
raise unless defs[773][:body].include?("return latest if latest &&") &&
  defs[773][:body].start_with?("latest = attrs[:user].mod_notes.last") &&
  File.read("#{root}/app/models/user.rb").include?("has_many :mod_notes,")
calls = files.flat_map do |f|
  File.readlines("#{root}/#{f}").each_with_index.filter_map do |line,n|
    next if line.strip.start_with?("def ")
    [f,n+1,line.strip] if line.match?(/ModNote\.|create_without_dupe!\(/)
  end
end
plans = [483,742,746,748,750,752,755,757,760,763,766,769,771,773,1007].map do |i|
  r = defs.fetch(i)
  n = r[:node].body.body.last
  ret = []
  r[:node].breadth_first_search do |x|
    ret << x.slice if Prism::ReturnNode === x
    raise if Prism::BreakNode === x || Prism::RescueNode === x
    false
  end
  raise unless ret == {760=>["return"],773=>["return latest"]}.fetch(i,[])
  model = [483,1007].include?(i) ? "::Moderation" : "::ModNote"
  if model == "::Moderation"
    raise unless n.receiver.slice == "Moderation" && n.block && !n.arguments
  elsif i == 773
    raise unless n.slice == "ModNote.create!(attrs)"
  else
    raise unless n.arguments.arguments.map(&:type) == [:keyword_hash_node]
  end
  op = {create:"create",create!:"bang",create_without_dupe!:"reuse"}.fetch(n.name)
  op = "reuse" if i == 773
  op = "guarded" if i == 760
  args = r[:signature].map do |_,name|
    case name
    when "moderator","user","reparent_user","mod","redeemer" then "::User"
    when "message" then "::Message"
    when "parent_comment" then "::Comment"
    when "story" then "::Story"
    when "reason","invitation_code" then "::String"
    when "reasons" then "::Array[::String]"
    when "attrs" then nil # heterogeneous records, no broad Hash contract
    else raise name
    end
  end
  sites = calls.select { _1.last.include?("#{r[:key].last}(") }
  raise if !args.empty? && sites.empty?
  {index:i,ir:{model:model,op:op},args:args,sites:sites,body:r[:body]}
end
Dir.mkdir(out)
input = "#{out}/create.json"
File.write(input,JSON.generate(plans.map { _1[:ir] }))
rule = "#{__dir__}/CreateFlow.lean"
log,ok = Open3.capture2("lean","--run",rule,input,*cut)
raise log unless ok.success?
outputs = JSON.parse(log.lines.last)
raise unless outputs.size == plans.size && (cut-["inputs","dispatch"]-outputs.flat_map(&:first)).empty?
plans.zip(outputs).each do |p,(deps,t)|
  i = p[:index]
  p[:deps] = deps+["dispatch"]
  args = p[:args]
  types = (cut.include?("inputs") ? Array.new(args.size) : args)+[t]
  types.fill(nil) if cut.include?("dispatch")
  p[:accepted] = types
  if types.all?
    emit.call(i,types,[])
  else
    defs[i][:slots].zip(types).each do |s,ty|
      raise if a[s[:index]].last
      a[s[:index]][1] = ty
    end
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
File.write("#{out}/proof.json",JSON.pretty_generate({stats:stats,plans:plans,log:log,digest:digest,cut:cut,rule:Bridge133.sha(rule)}))
p stats
