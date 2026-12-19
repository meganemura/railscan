require "json"
require "open3"
dir,proj,out,*cuts=ARGV
# Cross-check wb_subset.rb output using the generic Lean selector.
base=JSON.parse(File.read("#{proj}/projection.json"))
conflicts=JSON.parse(File.read("#{proj}/overlap.json")).select{|x|x["disagree"]}.map{|x|x["key"].take(3)}
source=File.read("#{dir}/Checked.lean")
links=source.scan(/^  requireRule rows \.(\w+) \.(\w+) (".*?")(?: &&)?$/)
raise unless links.size==43
available=[]
groups=base.group_by{|x|JSON.parse(x.fetch("key")).take(3)}.map do |k,slots|
  name=JSON.generate([k[0],k[1]=="true" ? "singleton" : "instance",k[2]])
  rule=slots.map{|s|s["rule"]}.compact.uniq
  raise if rule.size>1
  deps=links.filter_map{|caller,_,target|JSON.parse(target) if rule.include?(caller)}
  if %w[approve makeAccess makeRefresh makeCode].include?(rule.first) || Hash===rule.first
    deps << JSON.generate(["::Oauth::TokenDigester","instance","digest"])
  end
  available << name unless conflicts.include?(k) || rule.empty? || cuts.include?(rule.first)
  {key:name,premises:[name],requiresKeys:deps,slots:slots.map{|s|
    {key:JSON.parse(s["key"]).last,baseline:s.fetch("before"),proposed:s["proposal"]||""}
  }}
end
path="#{out}/selection.json"
File.write(path,JSON.generate({available:available,groups:groups}))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/../research/slot_projection/Projection.lean",path)
raise log unless ok.success?
actual=JSON.parse(log.lines.last)
expected=JSON.parse(File.read("#{out}/subset.json")).select{|x|x["declared"]&&!x["initializer"]}.map{|x|x["key"]}
raise [actual-expected,expected-actual].inspect unless actual.sort==expected.sort
puts log.lines[-2]
