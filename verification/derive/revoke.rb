require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
version = {
  "413c7da31e4ded31f54f82ca603b77e9ac60999c06d05d6586252ebf7653e340"=>[884,"5a3e043169608186a1c852a68bbfcbaff4e2f18c78900c6753386fd3413d690e"],
  "996af4f5b2f50c0c1e486e83028e095b40a0bfda97e8ae4aea6249fc1f71b5e9"=>[909,"93ebd8a8032cd8ac626009641ae5e667dca8915771ff3597ef1f7ce4f6b44cf2"]
}.fetch(Bridge133.sha("#{prior}/actual.json"))
raise unless Bridge133.sha("#{prior}/candidate.rbs")==version.last
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
# Method return indices identify whole contracts, including their input evidence.
# Caller results and callee parameter types can depend on each other.
laws={
  "sponge"=>[382,389,417,422,438,440,1068],
  "permit_moderation"=>[184],
  "avatar_bytes"=>[1068],
  "file_write"=>[388,394]
}
edges=[
  [382,381],[381,384],[384,386],[386,384],[384,388],[388,381],
  [389,392],[392,389],[392,394],[394,389],
  [440,429],[440,431],[429,434],[431,434],[434,438],[438,440],
  [1068,26],[1068,28],[184,183]
]
if version.first==909
  file=ENV.fetch("FORWARD_GRAPH")
  raise unless Bridge133.sha(file)=="a95c97e5c6a37ee1c2e86c09bb65c0afdb913c1fca9b1a024b6a15fdb674e89f"
  base,plans=JSON.parse(File.read(file))
  base.each { |i,_| laws["slot_#{i}"]=[i] }
  plans.each { |p| p.fetch("targets").each { |i| edges << [i,p.fetch("slot")] } }
  edges << [1068,22]
end
roots=cut.flat_map { laws.fetch(_1) }.uniq
Dir.mkdir(out)
file="#{out}/cut.json"
File.write(file,JSON.generate([roots,edges]))
rule="#{__dir__}/Revoke.lean"
log,ok=Open3.capture2e("lean","--run",rule,file)
raise log unless ok.success?
ids=JSON.parse(log.lines.last)
expected=roots.dup
loop do
  before=expected.size
  edges.reverse_each { |i,j| expected |= [j] if expected.include?(i) }
  break if expected.size==before
end
raise unless ids.sort==expected.sort
removed={}
ids.each do |i|
  row=rows.find { _1[:slots].last[:index]==i }
  raise unless row && !removed.key?(row[:key])
  removed[row[:key]]=row[:slots].map do |s|
    slot=a.fetch(s[:index])
    raise unless slot.last
    old=slot.last
    slot[1]=nil
    [s[:index],old]
  end
end
text=File.read("#{prior}/candidate.rbs")
seen=[]
RBS::Parser.parse_signature(text).last.reverse_each do |d|
  d.members.reverse_each do |m|
    key=[d.name.to_s,m.kind.to_s,m.name.to_s]
    next unless removed.key?(key)
    seen << key
    raise unless text[m.location.start_pos...m.location.end_pos]==m.location.source
    text[m.location.start_pos...m.location.end_pos]=""
  end
end
raise unless seen.sort==removed.keys.sort
RBS::Parser.parse_signature(text)
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/revoked.json",JSON.pretty_generate({laws:laws,cut:cut,removed:removed.to_a,rule:Bridge133.sha(rule),log:log,verified:[]}))
p [ids,a.count(&:last)]
