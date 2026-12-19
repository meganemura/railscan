# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "fe218076ee94c21a4268ef42871eff44df192c83d414af6304ab7f58af0db3a2"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "02a58e447f387bc48a2ca1011246048a53de69876f3826a46c1e5bf9db7d9691"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
emit = lambda do |i,types,deps|
  next unless (deps & cut).empty?
  r = defs.fetch(i)
  owner,side,name = r[:key]
  kinds = r[:signature].map(&:first)
  raise unless r[:slots].size == types.size && [[],["req"],["req","req"],["req","opt"]].include?(kinds)
  args = types[0...-1].zip(kinds).map { |t,k| k == "opt" ? "?#{t}" : t }
  decl = "class #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{args.join(", ")}) -> (#{types.last})\nend\n"
  d = RBS::Parser.parse_signature(decl).last.first
  m = d.members.first
  f = m.overloads.first.method_type.type
  raise unless [d.name.to_s,m.kind.to_s,m.name.to_s] == r[:key] &&
    (f.required_positionals+f.optional_positionals).map { _1.type.to_s }+[f.return_type.to_s] == types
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
js = "#{root}/app/javascript/user.js"
raise unless Bridge133.sha(js) == "6fb218d5bfd582d740d4d083559afc63b879f719a87bf4d686a726628d1dd6a4"
forms = %w[mod/domains/edit mod/origins/edit users/show hats/doff hat_requests/index].to_h do |view|
  fields = File.readlines("#{root}/app/views/#{view}.html.erb").grep(/f\.text_(field|area) :(banned_)?reason/)
  raise if fields.empty?
  [view,fields.map(&:strip)]
end
forms["moderation"] = File.readlines(js)[980,8]
lines = files.flat_map do |f|
  File.readlines("#{root}/#{f}").each_with_index.filter_map do |line,n|
    [f,n+1,line.strip] if line.include?("@user") || line.include?("delete_for_user(self)")
  end
end
plans = [448,504,507,525,541,592,595,614,616,621,624,785,798,801,932,1050,1053,1070,1071,1104].map do |i|
  r = defs.fetch(i)
  owner,side,name = r[:key]
  exits = []
  r[:node].breadth_first_search do |n|
    case n
    when Prism::ReturnNode
      raise unless n.arguments.nil?
      exits << n.location.start_offset
    when Prism::RescueNode, Prism::EnsureNode
      raise n.slice
    end
    false
  end
  node = r[:node].body.body.last
  tx = Prism::CallNode === node && node.name == :transaction
  if tx
    raise unless Prism::BlockNode === node.block
    node.block.breadth_first_search do |n|
      raise n.slice if Prism::BreakNode === n || Prism::NextNode === n
      false
    end
    node = node.block.body.body.last
  end
  tail = case node.slice
  when "true", "Comment.record_timestamps = true", "self.is_moderated = true" then "literal"
  when "m.save!", "c.save!", "save!", "save!(validate: false)" then "save"
  when "destroy!" then "destroy"
  else raise node.slice
  end
  deps = ["exits"]
  deps << "transaction" if tx
  deps << tail unless tail == "literal"
  args = r[:signature].map do |_,arg|
    case arg
    when "user","banner","disabler","unbanner" then "::User"
    when "reason" then "::String?"
    else raise arg
    end
  end
  sites = args.empty? ? [] : lines.select { _1.last.include?(".#{name}(") }
  # The same selector is used on Domain, Origin and User.
  receiver = {"::Domain"=>"@domain", "::Origin"=>"@origin", "::User"=>"buser"}[owner]
  sites.select! { _1.last.include?("#{receiver}.#{name}(") } if name.end_with?("ban_by_user_for_reason!")
  raise name if !args.empty? && sites.empty?
  {i:i,owner:owner,ir:{early:!exits.empty?,transaction:tx,tail:tail},source:r[:body],
   offsets:exits,deps:deps,args:args,sites:sites}
end
Dir.mkdir(out)
input = "#{out}/exits.json"
File.write(input,JSON.generate(plans.map { [_1[:owner],_1[:ir]] }))
rule = "#{__dir__}/SaveExit.lean"
log,ok = Open3.capture2("lean","--run",rule,input)
raise log unless ok.success?
results = JSON.parse(log.lines.last)
raise unless results.length == plans.size && (cut-["inputs","form","actor"]-plans.flat_map { _1[:deps] }).empty?
plans.zip(results).each do |p,ts|
  i = p[:i]
  p[:result] = ts.join(" | ") if (p[:deps] & cut).empty?
  active = p[:args].map.with_index do |t,j|
    t unless cut.include?("inputs") || cut.include?(j.zero? ? "actor" : "form")
  end
  p[:active_args] = active
  p[:inputs] = active.all?
  if p[:result] && (p[:inputs] || p[:args].empty?)
    emit.call(i,p[:args]+[p[:result]],[])
  else
    defs[i][:slots].zip(active+[p[:result]]).each do |s,t|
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
File.write("#{out}/save.json",JSON.pretty_generate({stats:stats,forms:forms,js:Bridge133.sha(js),cut:cut,plans:plans,log:log,rule:Bridge133.sha(rule),digest:digest}))
p stats
