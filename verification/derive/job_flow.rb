# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "f18abd5aa7c123fd2cbc7e276f8c9488dd3b5811d71f434e1212f861e6973966"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "72710723440fbbf6d91cec28bf8814bd797516a8aaa8c050184e92eddaa93e47"
ledger = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == ledger.map(&:first)
files = Dir.glob("#{root}/app/**/*.rb").sort.map { [_1.delete_prefix("#{root}/"),Bridge133.sha(_1)] }
raise unless Digest::SHA256.hexdigest(JSON.generate(files)) == "fb975de2c86601b96ed65dc7f293ef693ee114462db35921cd39f428305315d0"
require_relative "job_origin"
census = []
files.each do |path,sha|
  ast = Prism.parse(File.binread("#{root}/#{path}"))
  raise path unless ast.success?
  walk = lambda do |n|
    if Prism::CallNode === n && [:perform_later,:perform_now].include?(n.name)
      receiver = n.receiver
      receiver = receiver.receiver if Prism::CallNode === receiver && receiver.name == :set
      raise unless Prism::ConstantReadNode === receiver && n.arguments.arguments.one?
      arg = n.arguments.arguments.first
      line = n.message_loc.start_line
      model,origin,deps = JobOrigin.derive(rows,path,n,arg,ledger,root)
      builder = JobOrigin.builder(root,ledger,origin,deps)
      census << {builder:builder,site:census.size,path:path,sha:sha,line:line,span:[arg.location.start_offset,arg.location.end_offset],
        arg:arg.slice,origin:origin,job:"::#{receiver.name}",model:model,deps:deps}
    end
    n.compact_child_nodes.each { walk.call(_1) }
  end
  walk.call(ast.value)
end
raise unless census.size == 12
jobs = census.group_by { _1[:job] }.map do |owner,edges|
  defs = rows.select { _1[:key] == [owner,"instance","perform"] }
  raise unless defs.one?
  r = defs.first
  raise unless r[:signature].one? && %w[req rest].include?(r[:signature].first.first)
  rest = r[:signature].first.first == "rest"
  if rest
    body = r[:node].body.body
    call = body.first
    raise unless body.one? && Prism::CallNode === call && call.name == :each && call.block &&
      Prism::LocalVariableReadNode === call.receiver && call.receiver.name.to_s == r[:signature].first.last
  end
  {job:owner,sites:edges.map { _1[:site] },edges:edges,model:edges.first[:model],eachRest:rest,
   slots:r[:slots].map { _1[:index] }}
end
raise unless (cut - census.flat_map { _1[:deps] } - %w[closed_calls dispatch global_id array_each no_escape stable_elements]).empty?
Dir.mkdir(out)
input = "#{out}/jobs.json"
File.write(input,JSON.pretty_generate(jobs))
log,ok = Open3.capture2("lean","--run","#{__dir__}/JobFlow.lean",input,*cut)
raise log unless ok.success?
accepted = JSON.parse(log.lines.last)
raise unless accepted.size == jobs.size
fragment = +""
added = []
jobs.zip(accepted).each do |j,(arg,ret)|
  next unless arg
  a,b = j[:slots]
  raise unless !ledger[a].last && !ledger[b].last
  ledger[a][1] = j[:model]
  added << a
  next unless ret
  ledger[b][1] = "::Array[#{j[:model]}]"
  added << b
  fragment << "class #{j[:job]}\n  def perform: (*#{ledger[a].last}) -> #{ledger[b].last}\nend\n"
end
decoded = RBS::Parser.parse_signature(fragment).last.map do |d|
  f = d.members.first.overloads.first.method_type.type
  [d.name.to_s,f.rest_positionals.type.to_s,f.return_type.to_s]
end
raise unless decoded == jobs.filter_map { |j| a,b=j[:slots]; [j[:job],ledger[a].last,ledger[b].last] if added.include?(b) }
text = File.read("#{prior}/candidate.rbs")+fragment
RBS::Parser.parse_signature(text)
stats = rows.map do |r|
  n = r[:slots].count { ledger[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:ledger.count(&:last),total:ledger.size,added:added,verified:[])
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(ledger))
File.write("#{out}/report.json",JSON.pretty_generate({stats:stats,audit:log,cut:cut,inputs:files,
  checker:Bridge133.sha("#{__dir__}/JobFlow.lean")}))
p stats
