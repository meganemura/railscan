# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "3c16d0c8c33f9c180bca2609eebaf8c24d18aabd3ee2951426a21ebed1ecb6d7"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "7052f39c8dd023d5d5ed9ee0d7a0ad132f82258d9edfa783a64ada523ee14604"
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
rule = "#{__dir__}/TextExit.lean"
log,ok = Open3.capture2("lean","--run",rule,"helpers")
raise log unless ok.success?
calls = files.flat_map do |f|
  File.readlines("#{root}/#{f}").each_with_index.filter_map do |line,n|
    [f,n+1,line.strip] unless line.strip.start_with?("def ")
  end
end
args = {
  286=>%w[::User ::Integer], 288=>["::Domain | ::Origin"],289=>[],
  298=>%w[::User? ::User],331=>%w[::Comment ::User?],
  333=>["::Integer | ::String"],335=>["::String"],341=>["::Hat"],
  344=>["::Hat","false | ::MatchData | nil"],350=>["::User?"],361=>%w[::User? ::User?]
}
raise unless defs[341][:body].include?("hl = hat.link.present? && hat.link.match(")
raise unless defs[331][:body].include?("comment.score") && defs[333][:body].include?("score.is_a? Integer")
raise unless defs[350][:body].scan("return true").size == 3 && defs[350][:body].end_with?("false")
plans = JSON.parse(log.lines.last).map do |i,(deps,values)|
  r = defs.fetch(i)
  raise unless File.read("#{root}/#{r[:path]}").include?("module #{r[:key].first.delete_prefix("::")}")
  sites = calls.select { _1.last.include?(r[:key].last) }
  raise i.to_s if sites.empty?
  deps << "dispatch"
  domains = args.fetch(i)
  inputs = domains.map.with_index do |t,j|
    keys = ["callers"]
    keys << "match" if i == 344 && j == 1
    keys << "score_reader" if i == 333
    keys << "url_input" if i == 335
    {type:t,deps:keys}
  end
  types = inputs.map { _1[:type] if (_1[:deps] & cut).empty? }
  types << ((deps & cut).empty? ? values.join(" | ") : nil)
  if types.all?
    emit.call(i,types,[])
  else
    r[:slots].zip(types).each do |s,t|
      raise if a[s[:index]].last
      a[s[:index]][1] = t
    end
  end
  {slot:i,inputs:inputs,output:values,deps:deps,source:r[:body],sites:sites,types:types}
end
raise unless (cut-plans.flat_map { _1[:deps]+_1[:inputs].flat_map { |x| x[:deps] } }).empty?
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
File.write("#{out}/helpers.json",JSON.pretty_generate({stats:stats,plans:plans,cut:cut,rule:Bridge133.sha(rule),digest:digest,log:log}))
p stats
