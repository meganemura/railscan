# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "1f3df43c57241bfd53bee0c48b698ae33fb76c9fcda47b036d18e8570fe87757"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "63a664b6deee7c7f008451af594a899f695247af91a075b88095eedb561fa4ef"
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
schema = "#{root}/db/schema.rb"
raise unless Bridge133.sha(schema) == "4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10"
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
# Candidate direct sites only. No claim of receiver closure or ERB execution.
sites = files.flat_map do |f|
  File.readlines("#{root}/#{f}").each_with_index.filter_map do |line,i|
    next if line.strip.start_with?("def ")
    next unless line.match?(/\.(comment_vote_summaries|story_votes_by_user_for_story_ids_hash|comment_votes_by_user_for_comment_ids_hash|ids_replied_to|hydrate)\b|\bhydrate\(/)
    [f,i+1,line.strip]
  end
end
views = sites.select { _1.first.end_with?(".erb") }
raise unless views.size == 2 && views.all? { |f,n,line|
  line.include?("@comments.hydrate(notification.notifiable)") &&
    File.readlines("#{root}/#{f}")[n-4,3].join.include?("when Comment") }
raise unless defs[554][:body].include?("comment_ids = comments.map(&:id)") &&
  sites.any? { _1.last.include?("@search.results.map(&:headline_id)") }
rule = "#{__dir__}/TopicFlow.lean"
audit,ok = Open3.capture2("lean","--run",rule)
raise audit unless ok.success?
raise unless [788,789].all? { a[_1].last == "bool" } && a[1032].last == "::String"
raise unless defs[1029][:body].include?("next story.save!") &&
  defs[1035][:body].include?("ensure") && defs[1023][:body].include?("super&.tap")
evidence = JSON.parse(audit.lines.last).map do |i,(deps,(args,values))|
  deps << "dispatch"
  deps << "story_input" unless args.empty?
  deps << "1032" if i == 1035
  types = args + [values.join(" | ")]
  emit.call(i,types,deps)
  {index:i,source:defs[i][:body],conditions:deps,enabled:(deps & cut).empty?,types:types}
end
raise unless (cut - evidence.flat_map { _1[:conditions] }).empty?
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
File.write("#{out}/topics.json",JSON.pretty_generate({stats:stats,evidence:evidence,cut:cut,sites:sites,
  sources:digest,schema:Bridge133.sha(schema),audit:audit,rule:Bridge133.sha(rule)}))
p stats
