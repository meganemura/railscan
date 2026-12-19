# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,window,out,*cut = ARGV
Dir.mkdir(out)
upstream = cut & %w[closed_calls global_id dispatch self_class builder_boot parameters180 parameters_merge unchanged_proxy]
raise unless system(RbConfig.ruby,"#{__dir__}/job_flow.rb",root,window,"#{out}/base",*upstream)
ledger = JSON.parse(File.read("#{out}/base/actual.json"))
cut -= upstream
cut << "sync_input" unless ledger[441].last == "::Story"
cut << "hotspot_input" unless ledger[395].last == "::Comment"
rows = Bridge133.inventory(root)
by_return = rows.to_h { [_1[:slots].last[:index],_1] }
check = lambda do |i,name|
  r = by_return.fetch(i)
  raise unless r[:key].last == name
  r[:node].body.body
end
# Pin the checked call graph to the same source census as job_flow.
raise unless check.call(442,"perform").last.slice == "StoryText.sync!(story)"
raise unless check.call(396,"perform").last.slice == "ModNotification.notice_hotspot(comment)"
sync = check.call(992,"sync!")
raise unless sync.first.slice == "st = find_or_initialize_by(id: story.id)" && sync.last.slice == "st.save!"
[776,778,780].each do |idx|
  body = by_return.fetch(idx)[:node].body.body
  raise unless body.last.name == :notice! && body.last.arguments.arguments.first.slice == by_return[idx][:params].first
  raise unless body[0...-1].all? { |g| g.statements.body.one? && g.statements.body.first.slice == "return" }
end
leaf = check.call(784,"notice!").last
raise unless leaf.name == :filter_map && leaf.receiver.slice == "User.active.moderators" &&
  leaf.block.body.slice.include?("find_or_create_by!") && leaf.block.body.slice.include?("rescue ActiveRecord::RecordNotUnique")
raise unless check.call(781,"notice_hotspots!").last.slice.include?('notice!(comment, "hotspot")')
def owner_of(rows,call)
  defs = rows.select { _1[:body]&.include?(call) && _1[:key][1] == "instance" }
  raise unless defs.one?
  defs.first[:key].first
end
story = owner_of(rows,"ModNotification.notice_story(self)")
comment = owner_of(rows,"ModNotification.notice_comment(self)")
raise if ledger[395].last && ledger[395].last != comment
raise if ledger[441].last && ledger[441].last != story
slots = ->(i) { by_return.fetch(i)[:slots].map { _1[:index] } }
flow = {syncArg:ledger[441].last || "",eventArg:ledger[395].last || "",selfArg:story,
  record:by_return.fetch(784)[:key].first,syncSlots:slots.call(992)+[442],
  eventSlots:[776,778,780,784].flat_map { slots.call(_1) }+[396]}
File.write("#{out}/flow.json",JSON.generate(flow))
log,ok = Open3.capture2("lean","--run","#{__dir__}/JobTail.lean","#{out}/flow.json",*cut)
raise log unless ok.success?
plans,added = JSON.parse(log.lines.last)
raise unless (cut - plans.flat_map(&:first)).empty?
raise unless added == plans.reject { |ds,_| !(ds & cut).empty? }.flat_map(&:last)
added.each do |i,t|
  raise unless ledger.fetch(i).last.nil?
  ledger[i][1] = t
end
parts = []
selected = by_return.select { |i,r| added.to_h.key?(i) }
selected.each do |i,r|
  owner,side,name = r[:key]
  argtypes = r[:slots][0...-1].map { ledger[_1[:index]].last }
  raise unless argtypes.all? && r[:signature].all? { _1.first == "req" }
  parts << "class #{owner}\n  def #{side == "singleton" ? "self." : ""}#{name}: (#{argtypes.join(", ")}) -> #{ledger[i].last}\nend\n"
end
fragment = parts.join
decoded = RBS::Parser.parse_signature(fragment).last.map do |d|
  m = d.members.first
  f = m.overloads.first.method_type.type
  [[d.name.to_s,m.kind.to_s,m.name.to_s],f.required_positionals.map { _1.type.to_s }+[f.return_type.to_s]]
end
raise unless decoded == selected.values.map { |r| [r[:key],r[:slots].map { ledger[_1[:index]].last }] }
text = File.read("#{out}/base/candidate.rbs")+fragment
RBS::Parser.parse_signature(text)
stats = rows.map do |r|
  n = r[:slots].count { ledger[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:ledger.count(&:last),total:ledger.size,verified:[])
File.write("#{out}/actual.json",JSON.generate(ledger))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/tails.json",JSON.pretty_generate({stats:stats,added:added,cut:cut,upstream:upstream,
  checker:Bridge133.sha("#{__dir__}/JobTail.lean"),audit:log,methods:selected.values.map { _1[:node].slice }}))
p stats
