require "digest"
require "json"
require "rbs"
require "open3"
dir,project,out,*cut=ARGV
def pin(path,sha)
  data=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(data)==sha
  data
end
checker="#{dir}/Checked.lean"
src=pin(checker,"e72b3d327ef19cf117d94c81fa6da28d5e91814fa71e123840aa9f5d0f879c10")
deps=src.scan(/^  requireRule rows \.(\w+) \.(\w+) (".*?")(?: &&)?$/)
raise unless deps.size==43
rows=JSON.parse(pin("#{dir}/whole.json","40b5825f3b0b329c843b3375c44f588072292ab977ec0cff35d2ed2c26094148"))
raise unless rows.size==523
ledger=rows.group_by{|g|g.fetch("key")}.filter_map do |k,gs|
  next unless gs.any?{|g|g["declared"]}
  raise k unless gs.one?
  [k,gs.first]
end.to_h
sigs=pin("#{dir}/candidate.rbs","594d89772fb58c253a8c3746e835f85bb4dd98937b8a316f21c21f1d945402d4")
base=JSON.parse(pin("#{project}/projection.json","02304337165654dd69f9d975c468caa7936fd4f9fa9a408ef39cb3387b2c1bf1"))
offers=JSON.parse(pin("#{project}/overlap.json","c73b783715e551b11c6072d9e51b2bdc980d9f305336cdb198ea3992d94fb242"))
def owner(key)
  o,s,n=key
  JSON.generate([o,s=="true" ? "singleton" : "instance",n])
end
held={}
base.each do |x|
  held[owner(JSON.parse(x["key"]))]="baseline" if %w[optional review].include?(x["status"])
end
offers.each{|x|held[owner(x["key"])]="conflict" if x["disagree"]}
rows.each{|g|held[g["key"]]="cut" if cut.include?(g["rule"])}
loop do
  size=held.size
  deps.each do |caller,callee,json|
    target=JSON.parse(json)
    next unless held.key?(target)
    rows.each{|g|held[g["key"]]||=target if g["rule"]==caller}
  end
  break if size==held.size
end
held.each_key do |k|
  g=ledger.fetch(k)
  g.merge!("declared"=>false,"rule"=>nil,"keyword"=>nil,"evidence"=>nil,
    "templates"=>{},"flow"=>[],"formats"=>[],"paths"=>[])
  g["slots"].each{|s|s.merge!("decoded"=>nil,"derived"=>nil)}
end
Dir.mkdir(out)
File.write("#{out}/held.json",JSON.pretty_generate(held))
file="#{out}/subset.json"
File.write(file,JSON.generate(rows))
log,ok=Open3.capture2e("lean","--run",checker,file)
raise log.lines.last(4).join unless ok.success?
keys=JSON.parse(log.lines.last)
def parse(data)
  RBS::Parser.parse_signature(data).last.to_h do |decl|
    raise unless decl.members.one?
    m=decl.members.first
    k=JSON.generate([decl.name.to_s,m.kind.to_s,m.name.to_s])
    [k,decl.location.source]
  end
end
all=parse(sigs)
selected=all.slice(*keys)
raise unless selected.size==keys.size
path="#{out}/subset.rbs"
File.write(path,selected.values.join("\n")+"\n")
raise unless parse(File.read(path))==selected
base.each do |s|
  next if keys.include?(owner(JSON.parse(s["key"])))
  s["proposal"]=nil
  s["after"]=s["before"]
  s["status"]="absent"
end
File.write("#{out}/projection.json",JSON.generate(base))
p [keys.size,held.values.tally,base.map{_1["status"]}.tally]
File.open("#{out}/slots.tsv","w") do |file|
  file.puts "owner\tsingleton\tname\tslot\ttype"
  base.each{|s|file.puts (JSON.parse(s.fetch("key"))+[s.fetch("after")]).join("\t")}
end
