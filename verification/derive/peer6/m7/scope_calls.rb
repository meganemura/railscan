require_relative "correspond"
require "open3"
root,ir,pair,out=ARGV
def pin(path,sha)
  raise unless Digest::SHA256.file(path).hexdigest==sha
  File.read(path)
end
rows=JSON.parse(pin(ir,"5b6d348f333c005037c413daa13caffbe20cc5e2cee245af52fca897a357371a"))
data=JSON.parse(pin("#{pair}/pair.json","3ac030f2bd8ba5964c564d7f9a23b371a809d90ef9cc04adad53bc593377ec11"))
pin("#{pair}/pair.rbs","0afca7698ed04f9a1ed2bff56df439c51fdbe4786775e37e5c606a1c554e9817")
slots=pin("#{pair}/envelopes.tsv","801241a56bff9c5d0c2cd58e0ec774c47fff9852db9129b397747b7c5b120920").lines
Dir.mkdir(out)
ledger=[]
file=""
[730,504].each do |line|
  owner,side,name,slot,ty=slots[line-1].chomp.split("\t")
  raise unless [side,slot,ty]==%w[false return untyped]
  hits=rows.select{|r|"::"+r["owner"]==owner && r["name"]==name && !r["singleton"]}
  raise unless hits.one?
  r=hits.first
  src=pin(File.join(root,r.fetch("file")),r.fetch("sha"))
  ast=Prism.parse(src)
  raise unless ast.success?
  defs=definitions(ast.value).select{|o,n|o==owner && n.name.to_s==name}
  raise unless defs.one?
  n=defs.first.last
  raise unless n.parameters.nil? && [n.location.start_offset,n.location.end_offset]==r.fetch_values("start","stop")
  audit=Replay.new(r["sha"])
  audit.match(n.body,r["ir"])
  data<<r["ir"]
  vis=line==504 ? "private " : ""
  kind=line==504 ? "class" : "module"
  file<<"#{kind} #{owner}\n  #{vis}def #{name}: () -> ::String?\nend\n"
  slots[line-1]=slots[line-1].sub(/untyped$/,"::String?")
  ledger<<{line:line,sites:audit.keys,source:r.slice("file","sha","start","stop"),requires:line==504 ? [731,732,733,734] : [737,738],assumptions:["owner/visibility","Link and FULL",line==504 ? "READ String, @scope String? after guard and receiver" : "scope reader String? including unsaved"]}
end
File.write("#{out}/calls.json",JSON.generate(data))
File.write("#{out}/calls.rbs",file)
ds=RBS::Parser.parse_signature(File.read("#{out}/calls.rbs")).last
raise unless ds.size==2
ds.zip(ledger).each do |d,row|
  o,_,name=slots[row[:line]-1].split("\t")
  m=d.members.first
  raise unless d.name.to_s==o && d.members.one? && m.name.to_s==name && m.overloads.one? && m.overloads.first.method_type.to_s=="() -> ::String?"
end
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"ScopeCalls.lean"),"#{out}/calls.json")
raise log unless status.success?
puts log
File.write("#{out}/calls-ledger.json",JSON.pretty_generate(ledger))
File.write("#{out}/envelopes.tsv",slots.join)
