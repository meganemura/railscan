# frozen_string_literal: true
require "json"
require "digest"
require "open3"
require "rbs"
dir = ARGV.fetch(0)
def load_json(dir,file)
  JSON.parse(File.read("#{dir}/#{file}.json"))
end
rows = load_json(dir,"requests")
actual = load_json(dir,"observed")
later = load_json(dir,"later")
def ids(owner,chain)
  chain.map { |kind,path,line,sha| JSON.generate([owner,kind,path,line,sha]) }
end
def prepare(row,live)
  owner = row.fetch("owner")
  raise unless row["source"] == Digest::SHA256.file("#{__dir__}/entry_cases.rb").hexdigest
  row.merge(expected:ids(owner,row.fetch("chain")),live:ids(owner,live))
end
base = rows.map { prepare(_1,_1.fetch("chain")) }
changed = rows.map { prepare(_1,later.fetch(_1["owner"])) }
unknown = base.map { _1.merge("initial"=>nil) }
# Separate normal String#to_s postcondition. Never assume this by default.
protocol = base.map do |r|
  r.merge("hooks"=>r["hooks"].map { |h| h["kind"] == "opaque" ?
    {"kind"=>"assign","value"=>"::String"} : h })
end
file = "#{dir}/input.json"
File.write(file,JSON.pretty_generate(base+changed+unknown+protocol))
log,ok = Open3.capture2("lean","--run","#{__dir__}/Entry.lean",file)
raise log unless ok.success?
answers = JSON.parse(log.lines.last)
raise unless answers.size == 4*rows.size
a,b,c,d = answers.each_slice(rows.size).to_a
raise unless [a,b,c,d].map { _1.compact.size } == [6,5,2,7]
raise unless rows.zip(a,b).filter_map { |r,x,y| r["owner"] unless x==y } == ["LateJob"]
raise unless actual.size == rows.size
[a,d].each do |bounds|
  bounds.zip(actual).each { |ts,seen| raise if ts && !(seen-ts).empty? }
end
File.write("#{dir}/answers.json",JSON.pretty_generate([a,b,c,d]))
# Context-specific test interfaces for the inherited identity body, never
# the signature of perform_now or perform_later.
{"base"=>a,"changed"=>b,"unknown"=>c,"protocol"=>d}.each do |label,bounds|
  sig = rows.zip(bounds).filter_map do |row,ts|
    next unless ts
    raise unless ts.all? { %w[::String ::Coupon nil ::Integer].include?(_1) }
    t = "(#{ts.join(" | ")})"
    "interface ::_#{row.fetch("owner")}Entry\n  def perform: (#{t}, bool) -> #{t}\nend\n"
  end.join
  RBS::Parser.parse_signature(sig)
  File.write("#{dir}/#{label}.rbs",sig)
end
puts [a,b,c,d].map { _1.compact.size }.inspect

# Only the exact opaque write recognized in entry_probe invokes to_s.
# The effective method lookup must match, and the incoming type must be
# confined to Coupon. Unknown inputs do not inherit this assumption.
lookup = load_json(dir,"lookup")
def specialize(rows,lookup)
  return rows unless lookup == {"owner"=>"Kernel","source"=>nil,"ordinary"=>true,"singleton_owner"=>"Kernel"}
  rows.map do |r|
    r.merge("hooks"=>r["hooks"].map { |h| h["kind"]=="opaque" ? h.merge("kind"=>"couponToString") : h })
  end
end
replay = specialize(base,lookup) + specialize(unknown,lookup) +
  specialize(base,lookup.merge("ordinary"=>false)) + specialize(changed,lookup)
narrow = "#{dir}/specialized.json"
File.write(narrow,JSON.generate(replay))
log,ok = Open3.capture2("lean","--run","#{__dir__}/Entry.lean",narrow)
raise log unless ok.success?
normal,no_input,unmatched,late = JSON.parse(log.lines.last).each_slice(rows.size).to_a
raise unless no_input == c && unmatched == a
raise unless normal == d && normal.zip(late).each_index.select { normal[_1]!=late[_1] } ==
  [rows.index { _1["owner"] == "LateJob" }]
File.write("#{dir}/specialized-answers.json",JSON.generate([normal,no_input,unmatched,late]))
puts "Bound Kernel lookup and singleton input reproduce the protocol signatures"
