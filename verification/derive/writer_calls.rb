# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "710d702daff41423350e10f3028d6c9cbd69cad0bfd30ed6df093445bd8d1385"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "40e6c2b0cb52cf045315a240f75a67cbcc55a4d289c7a5cb23a83c769acdbbbb"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
laws = {
  "inputs"=>"ordinary scalar form and internal text values; nullable for optional text; no hidden writers",
  "assignment"=>"plain writer or index assignment, no splat, normal completion only",
  "markdown"=>"same-owner generated_markeddown* binding and prior return slot",
  "checkbox"=>"normal Rails checkbox 0/1 strings; Time.current or nil",
  "title"=>"to_s.strip.gsub.gsub on String with ordinary builtins",
  "category"=>"scalar select option and Category.find_by returns Category or nil"
}
raise unless (cut-laws.keys).empty?
plans = [
  [499,509,"markdown"],[737,738,"markdown"],[905,909,"markdown"],
  [929,nil,"checkbox"],[950,nil,"title"],[1000,nil,"category"]
].map do |i,via,law|
  r = defs.fetch(i)
  last = r[:node].body.body.last
  raise unless r[:key].last.end_with?("=") && r[:signature].map(&:first) == ["req"] &&
    Prism::CallNode === last && last.attribute_write? && !last.safe_navigation?
  rhs = last.arguments.arguments.last
  values = case law
  when "markdown"
    raise unless defs[via][:key] == [r[:key].first,"instance",rhs.slice]
    [a.fetch(via).last || raise]
  when "checkbox" then ["::Time","::ActiveSupport::TimeWithZone","nil"]
  when "title" then ["::String"]
  when "category" then ["::Category","nil"]
  end
  inputs = %w[checkbox category].include?(law) ? ["::String"] : ["::String","nil"]
  {slot:i,source:r[:body],key:r[:key],rhs:rhs.slice,via:via,deps:["inputs","assignment",law],
    inputs:inputs,outputs:values}
end
Dir.mkdir(out)
input = "#{out}/writer.json"
File.write(input,JSON.generate(plans.map { _1.slice(:inputs,:outputs) }))
rule = "#{__dir__}/WriterCalls.lean"
log,ok = Open3.capture2e("lean","--run",rule,input)
raise log unless ok.success?
plans.zip(JSON.parse(log.lines.last)).each do |plan,(assigned,sent)|
  next unless (plan[:deps]&cut).empty?
  r = defs.fetch(plan[:slot])
  owner,_,name = r[:key]
  arg = assigned.join(" | ")
  ret = sent.join(" | ")
  fragment << "class #{owner}\n  def #{name}: (#{arg}) -> (#{ret})\nend\n"
  r[:slots].zip([arg,ret]).each do |s,t|
    raise if a[s[:index]].last
    a[s[:index]][1] = t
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
File.write("#{out}/writer-evidence.json",JSON.pretty_generate({plans:plans,laws:laws,digest:digest,cut:cut,rule:Bridge133.sha(rule),stats:stats,log:log}))
p stats
