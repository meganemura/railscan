# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,extra,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "cc191cd19004acbe01d5143a230f53f16fe75aa5eac17ef3f6caac3da378ed95"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "8c572aa7125b7b30c35a1e2d64858026191b494689a8971de3f3d1f8e931b4e8"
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
raise unless Bridge133.sha(extra) == "b9c63bcdd347598fe8f62fc3513a4c0a9dbdaa5d73e6c70514e76c5bf5a4e252"
ast = Prism.parse_file(extra)
raise unless ast.success?
providers = {}
ast.value.breadth_first_search do |n|
  if Prism::DefNode === n && [:to_html,:to_raw].include?(n.name)
    raise if providers.key?(n.name)
    providers[n.name] = n.slice
  end
  false
end
raise unless providers.fetch(:to_html).scan(/\.html_safe/).size == 3 &&
  providers.fetch(:to_raw).include?("root.to_commonmark")
rule = "#{__dir__}/TextExit.lean"
log,ok = Open3.capture2("lean","--run",rule)
raise log unless ok.success?
plans = JSON.parse(log.lines.last).map do |i,(deps,ts)|
  r = defs.fetch(i)
  body = r[:body]
  %w[to_html to_raw].each do |method|
    raise unless !deps.include?(method) || body.start_with?("Markdowner.#{method}(")
  end
  raise if deps.include?("super") && body != "super&.html_safe"
  raise if deps.include?("join") && !body.include?(".join(")
  raise if i == 390 && !body.include?("rescue Errno::ENOENT")
  deps << "dispatch"
  if (deps & cut).empty?
    if r[:params].empty?
      emit.call(i,[ts.join(" | ")],deps)
    else
      raise if a[i].last
      a[i][1] = ts.join(" | ")
    end
  end
  {slot:i,body:body,deps:deps,bound:ts}
end
raise unless (cut-plans.flat_map { _1[:deps] }).empty?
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
File.write("#{out}/text.json",JSON.pretty_generate({stats:stats,plans:plans,extra:Bridge133.sha(extra),
  providers:providers,cut:cut,digest:digest,rule:Bridge133.sha(rule),log:log}))
p stats
