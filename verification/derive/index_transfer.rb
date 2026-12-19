# frozen_string_literal: true
require_relative "bridge133"
require "open3"

root, prior, out, *cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "4f73773a6027f69491e650f36d01b1e3adf9f829df3bb1143e7c937c492465bc"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "2694148b1188e058a71f66be0db1f05f0000a0ec6b6759ad198b7b9b01cba199"
ledger = JSON.parse(File.read("#{prior}/actual.json"))
base = File.read("#{prior}/candidate.rbs")
rows = Bridge133.inventory(root)
raise unless ledger.map(&:first) == rows.flat_map { |r| r[:slots].map { _1[:id] } }
owner = "::CommentVoteHydrator"
select = lambda do |o,n|
  rs = rows.select { _1[:key] == [o,"instance",n] }
  raise unless rs.one? && rs.first[:sha] == "a747ceafa52f8b1c4fdf3fcf4d032a321c443e16337ff4cc5aa6d31fb9a074dc"
  rs.first
end
origin = select.call(owner,"hydrate")
exits = origin[:node].body.body.values_at(0,1,-1).map { _1.location.start_offset }
raise unless exits == [793,824,1038]
log,ok = Open3.capture2("lean","--run","#{__dir__}/IndexTransfer.lean",*cut)
raise log unless ok.success?
plan = JSON.parse(log.lines.last)
raise unless plan.size == 6 && (cut - plan.flat_map(&:last)).empty?
evidence = []
fragment = +""
[owner,"#{owner}::StoryThreadWindow"].each do |o|
  members = []
  %w[[] first last].each do |n|
    r = select.call(o,n)
    enabled,deps = plan.shift
    slot = r[:slots].last
    raise unless ledger.fetch(slot[:index]).last.nil?
    integer_only = n == "[]"
    raise unless r[:params] == (integer_only ? ["index"] : [])
    evidence << {id:slot[:id],index:slot[:index],enabled:enabled,deps:deps,
      domain:integer_only ? "integer_only" : "zero_args",source:r[:node].slice}
    next unless enabled
    # Do not narrow the public index domain or count a partial overload.
    next if integer_only
    ledger[slot[:index]][1] = "::Comment?"
    members << "  def #{n}: () -> ::Comment?"
  end
  fragment << "class #{o}\n#{members.join("\n")}\nend\n" unless members.empty?
end
parsed = RBS::Parser.parse_signature(fragment).last.flat_map do |d|
  d.members.map do |m|
    raise unless m.kind == :instance && m.overloads.one?
    [select.call(d.name.to_s,m.name.to_s)[:slots].last[:index],m.overloads.first.method_type.type.return_type.to_s]
  end
end
raise unless parsed == evidence.filter_map { |e| [e[:index],"::Comment?"] if e[:enabled] && e[:domain]=="zero_args" }
text = base.chomp + "\n" + fragment
RBS::Parser.parse_signature(text)
stats = rows.map do |r|
  typed = r[:slots].count { ledger[_1[:index]].last }
  typed.zero? ? :none : typed == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:ledger.count(&:last),total:ledger.size,delta:parsed.size,verified:[])
Dir.mkdir(out)
File.write("#{out}/actual.json",JSON.generate(ledger))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/index.json",JSON.pretty_generate({origin:origin[:slots].last[:id],exits:exits,
  rule:Bridge133.sha("#{__dir__}/IndexTransfer.lean"),audit:log,cut:cut,evidence:evidence,stats:stats}))
p stats
