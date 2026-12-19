# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,sponge,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "fb9ecbd50bfeeac6817a1e5788aee3326306ce2810de8c1fe33dc078591264b9"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "5c593afb8e689126247c2242ad53b1e659ce893f2270ccab43f21c1e26ef5455"
src = File.binread(sponge)
raise unless Digest::SHA256.hexdigest(src) == "54d0301602dc988643b53c59937e6703a2a94cc6ed1e13f8acd67b0bc500a0a2"
ast = Prism.parse(src)
raise unless ast.success?
sponge_defs = []
Inventory.walk(ast.value,"",sponge_defs)
fetch = sponge_defs.select { |r| r[:key].first == "::Sponge" && %i[fetch try_fetch].include?(r[:key].last) }
raise unless fetch.size == 2 && fetch.first[:body].include?("limit - 1")
ledger = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == ledger.map(&:first)
by_id = rows.to_h { [_1[:slots].last[:index],_1] }
raise unless ledger[977].last == "::Pathname" && ledger[566].last == "::Integer"
raise unless by_id.fetch(378)[:body].include?('FileUtils.rm_f(Dir.glob("#{story_dir}.*"))')
raise unless by_id.fetch(380)[:body] == "StoryImage.new(story).generate(story.url)" &&
  by_id.fetch(980)[:body].include?("File.rename(temp_path, path)")
raise unless by_id.fetch(440)[:body].include?("send_webmention(Routes.story_short_id_url(story)") &&
  rows.any? { _1[:key] == ["::SendWebmentionJob","instance","send_webmention"] && _1[:body].include?("sp.try_fetch(") }
raise unless by_id.fetch(978)[:body] == "path.exist?" && by_id.fetch(567)[:body].lines.last.strip == "@size = size"
rule = "#{__dir__}/NormalTail.lean"
log,ok = Open3.capture2("lean","--run",rule,*cut)
raise log unless ok.success?
plans = JSON.parse(log.lines.last).to_h
raise unless (cut - plans.values.flat_map(&:first) - %w[normal_paths dispatch]).empty?
targets = {"remove"=>378,"rename"=>380,"web"=>440,"exists"=>978,"assignment"=>567}
raise unless plans.keys == targets.keys
fragment = +""
proof = []
targets.each do |name,i|
  deps,t = plans.fetch(name)
  raise unless t.nil? == !((deps+%w[normal_paths dispatch]) & cut).empty?
  next unless t
  r = by_id.fetch(i)
  owner,side,method = r[:key]
  raise unless side == "instance" && !ledger[i].last
  proof << {index:i,id:ledger[i].first,source:r[:node].slice,type:t,premises:deps}
  # The actual assignment value is a body fact, not a replacement for RBS void.
  next if method == "initialize"
  args = r[:slots][0...-1].map { ledger[_1[:index]].last }
  raise unless args.all? && r[:signature].all? { _1.first == "req" }
  decl = "class #{owner}\n  def #{method}: (#{args.join(", ")}) -> (#{t})\nend\n"
  d = RBS::Parser.parse_signature(decl).last.first
  m = d.members.first
  f = m.overloads.first.method_type.type
  raise unless [d.name.to_s,m.kind.to_s,m.name.to_s] == r[:key] &&
    f.required_positionals.map { _1.type.to_s } == args && f.return_type.to_s == t
  ledger[i][1] = t
  fragment << decl
end
text = File.read("#{prior}/candidate.rbs")+fragment
if cut.include?("pathname")
  path_decl = "class ::StoryImage\n  def path: () -> ::Pathname\nend\n"
  raise unless text.scan(path_decl).one?
  text.sub!(path_decl,"")
  ledger[977][1] = nil
end
RBS::Parser.parse_signature(text)
stats = rows.map do |r|
  n = r[:slots].count { ledger[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:ledger.count(&:last),total:ledger.size,verified:[])
Dir.mkdir(out)
File.write("#{out}/actual.json",JSON.generate(ledger))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/tail.json",JSON.pretty_generate({stats:stats,proof:proof,cut:cut,checker:Bridge133.sha(rule),
  audit:log,sponge:Bridge133.sha(sponge),extra:fetch.map { _1[:site] }}))
p stats
