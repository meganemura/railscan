# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "87a1957f1ad6573ff8f1c1016ad8d4270b601f0e645fa108cf58216db59a0b3e"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "179e535d8c2c59cf27959a563156ada87fcefc5167e042b15f665b2b8174c426"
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
raise unless [401,414,418].map { a[_1].last } == %w[::Comment ::Message ::ModMailMessage]
raise unless File.read("#{root}/app/models/mod_mail.rb").include?('has_many :recipients, through: :mod_mail_recipients, source: :user, class_name: "User"')
calls = []
[402,404,407,409,411,413,415,417,419,422].each do |i|
  defs[i][:node].breadth_first_search do |n|
    if Prism::CallNode === n
      calls << [i,n.name.to_s,n.location.start_offset,n.slice.lines.first.strip]
    end
    raise n.slice if [409,413].include?(i) && [Prism::ReturnNode,Prism::BreakNode].any? { _1 === n }
    false
  end
end
targets = [404,407,409,411,413,417,422]
edges = targets.to_h do |i|
  [i,calls.select { _1[1] == defs[i][:key].last }.map(&:first)]
end
raise unless edges == {404=>[402],407=>[409,413],409=>[404],411=>[413],413=>[404],417=>[415],422=>[419]}
raise unless [409,413].all? { defs[_1][:node].body.body.last.slice.start_with?("to_notify.each do") }
raise unless defs[404][:body].end_with?("deliver_mention_notifications(comment)") &&
  defs[407][:body].include?("rescue ActiveRecord::RecordNotUnique\n    false") &&
  defs[411][:body].scan("users_following_thread <<").length == 2
slots = {}
put = lambda do |index,ty,*routes|
  slots[index] = {expected:[ty],routes:routes.map { |deps| {origin:ty,deps:deps+["dispatch"]} }}
end
comment = %w[401 history rest_each]
mention = %w[active_users to_a select]
reply = %w[story_user parent_user set select]
stable = %w[reject each_identity stable_class no_array_escape]
{403=>%w[402],408=>%w[402 404],412=>%w[402 404],410=>%w[402 404 413]}.each do |i,path|
  put.call(i,a[401].last,comment+path)
end
put.call(406,a[401].last,comment+%w[402 404 409],comment+%w[402 404 413])
put.call(405,"::User",mention,reply)
put.call(407,"bool",%w[create persisted],%w[unique_rescue])
put.call(411,"::Set[::User]",%w[story_user set],%w[parent_user set])
put.call(409,"::Array[::User]",mention+stable)
put.call(413,"::Array[::User]",reply+stable+%w[enumerable_select])
put.call(404,"::Array[::User]",mention+stable+%w[409])
put.call(416,a[414].last,%w[414 history rest_each])
put.call(420,a[418].last,%w[418 history rest_each])
put.call(421,"::User",%w[recipients through_user])
raise unless (cut-slots.values.flat_map { |s| s[:routes].flat_map { _1[:deps] } }).empty?
Dir.mkdir(out)
input = "#{out}/routes.json"
File.write(input,JSON.generate(slots.values))
sem = "#{__dir__}/NotifySemantics.lean"
rule = "#{__dir__}/Delivery.lean"
theorems,ok = Open3.capture2("lean",sem)
raise theorems unless ok.success?
log,ok = Open3.capture2("lean","--run",rule,input,*cut)
raise log unless ok.success?
values = JSON.parse(log.lines.last)
raise unless values.length == slots.size
typed = slots.keys.zip(values.map { _1&.join(" | ") }).to_h
targets.each do |i|
  types = defs[i][:slots].map { typed[_1[:index]] }
  if types.all?
    emit.call(i,types,[])
  else
    defs[i][:slots].zip(types).each do |s,t|
      raise if a[s[:index]].last
      a[s[:index]][1] = t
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
File.write("#{out}/notify.json",JSON.pretty_generate({stats:stats,cut:cut,calls:calls,edges:edges,
  slots:slots,typed:typed,rule:Bridge133.sha(rule),model:Bridge133.sha(sem),digest:digest,log:log,theorems:theorems}))
p stats
