# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "ecd092b6da2eba1a6349a7e5ae87ec89c34784a3986f15bbd6b9e912484d959e"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "d9140b2ab0e9c4606f9ca974be5ea96a43eb0939c5243e3a1b2050aab33f7a9e"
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
rule = "#{__dir__}/BlockSummary.lean"
audit,ok = Open3.capture2("lean","--run",rule)
raise audit unless ok.success?
plans = JSON.parse(audit.lines.last)
raise unless plans.map(&:first) == [556,1122,1123,1087,1125,1128,1131,1134]
origin = defs.fetch(556)
raise unless origin[:node].body.body.values_at(0,1,-1).map { _1.location.start_offset } == [793,824,1038]
identity,ok = Open3.capture2("lean","#{__dir__}/IndexTransfer.lean")
raise identity unless ok.success?
vote = Prism.parse_file("#{root}/app/models/vote.rb").value.statements.body.first
tables = {}
vote.body.body.grep(Prism::ConstantWriteNode).each do |n|
  raise unless n.value.name == :freeze
  expr = n.value.receiver
  entries = []
  if Prism::CallNode === expr
    raise unless expr.name == :merge
    entries = tables.fetch(expr.receiver.name)
    expr = expr.arguments.arguments.fetch(0)
  end
  raise unless Prism::HashNode === expr
  tables[n.name] = entries + expr.elements.map do |pair|
    [pair.key,pair.value].map { |x| raise unless Prism::StringNode === x; x.unescaped }
  end
end
raise unless %i[ALL_COMMENT_REASONS ALL_STORY_REASONS].all? { |k| tables.key?(k) && defs[1123][:body].include?("#{k}[reason]") }
evidence = plans.map do |i,(deps,types)|
  r = defs.fetch(i)
  calls = []
  r[:node].breadth_first_search do |n|
    calls << n.name.to_s if Prism::CallNode === n
    false
  end
  raise unless (deps & %w[pluck each group_by joins find_each each_with_object story_id comments]) - calls == []
  raise unless !deps.include?("record") || r[:body].include?("= {vote: v.vote, reason: v.reason}")
  raise unless !deps.include?("default_false") || r[:body].include?("Hash.new { false }")
  deps += %w[stable_dispatch]
  deps += %w[where schema cast no_escape] if [1087,1125,1128,1131,1134].include?(i)
  deps << "input_#{i}" unless r[:params].empty?
  if i == 1128
    # No caller found. The projected row bound needs no argument guess.
    deps.delete("input_1128")
    raise unless types.one? && !a[i].last
    a[i][1] = types.first if (deps & cut).empty?
  else
    emit.call(i,types,deps)
  end
  {slots:r[:slots].last(types.size).map { _1[:index] },source:r[:body],calls:calls,conditions:deps,enabled:(deps & cut).empty?,types:types}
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
File.write("#{out}/blocks.json",JSON.pretty_generate({stats:stats,cut:cut,evidence:evidence,
  tables:tables,identity:identity,audit:audit,rule:Bridge133.sha(rule),schema:Bridge133.sha(schema)}))
p stats
