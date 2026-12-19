# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "090048b7a8bec55f699b6a315ae2682dfa562318a1a84e45fdea774f915c5521"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "6118ec8685611239b6d669223a8cdc3ee3a57efa207553791f92e560c56d9cda"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
rules = ["perform_later","guard","dispatch"]
raise unless (cut-rules).empty?
plans = [511,535,956].map do |i|
  r = defs.fetch(i)
  raise unless r[:params].empty? && r[:key][1] == "instance"
  body = r[:node].body.body
  last = body.last
  if Prism::IfNode === last
    raise if last.subsequent || !last.statements.body.one?
    call = last.statements.body.first
  else
    raise unless body.length == 2 && Prism::UnlessNode === body.first &&
      body.first.statements.slice == "return" && !body.first.else_clause
    call = last
  end
  raise unless Prism::CallNode === call && !call.safe_navigation? && !call.block &&
    call.name == :perform_later && call.arguments.slice == "self" &&
    Prism::ConstantReadNode === call.receiver
  job = call.receiver.slice
  raise unless %w[HotspotIndexJob SyncStoryTextJob].include?(job)
  path = "app/jobs/"+job.gsub(/([a-z])([A-Z])/,'\1_\2').downcase+".rb"
  raise unless File.read("#{root}/#{path}").include?("class #{job} < ApplicationJob")
  {slot:i,job:"::#{job}",path:path,source:r[:body],deps:rules}
end
rule = "#{__dir__}/Enqueue.lean"
log,ok = Open3.capture2e("lean","--run",rule,*plans.map { _1[:job] })
raise log unless ok.success?
plans.zip(JSON.parse(log.lines.last)).each do |plan,ts|
  i = plan[:slot]
  r = defs.fetch(i)
  plan[:types] = ts
  next unless cut.empty?
  ty = ts.join(" | ")
  raise if a[i].last
  a[i][1] = ty
  fragment << "class #{r[:key].first}\n  def #{r[:key].last}: () -> (#{ty})\nend\n"
end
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
File.write("#{out}/enqueue.json",JSON.pretty_generate({plans:plans,rule:Bridge133.sha(rule),digest:digest,cut:cut,stats:stats,log:log}))
p stats
