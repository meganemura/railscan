require_relative "evidence_order"

def row(name,dep=nil,manifest="v1")
  {"key"=>name,"origin"=>{"dependency"=>dep,"manifest"=>manifest}}
end

def graph(*rows)
  EvidenceOrder.snapshot({"boot"=>"snapshot","sources"=>{"a"=>"v1"},"evidence"=>rows.map { _1.merge("boot"=>"snapshot") }})
end

a = graph(row("c","b"),row("b","a"),row("a"),row("other"))
b = graph(row("a",nil,"v2"),row("b","a"),row("c","b"),row("other"))
raise unless EvidenceOrder.replay(a,b)[:held].sort == %w[a b c]
raise unless EvidenceOrder.replay(a,a)[:held].empty?
cycle = graph(row("x","y"),row("y","x"))
raise unless EvidenceOrder.replay(cycle,cycle)[:trace].empty?
seen = []
EvidenceOrder.replay(a,a)[:trace].each do |s|
  raise unless (s[:needs] - seen).empty?
  seen << s[:head]
end
puts "evidence ordering OK"
def from_sources(files)
  EvidenceOrder.snapshot({"boot"=>"snapshot","sources"=>files,
    "evidence"=>[row("a").merge("boot"=>"snapshot")]})
end
old = from_sources({"a"=>"v1"})
added = from_sources({"a"=>"v1","caller"=>"v2"})
raise unless EvidenceOrder.replay(old,added)[:trace].empty?
raise unless EvidenceOrder.replay(added,old)[:trace].empty?
raise unless added == from_sources({"caller"=>"v2","a"=>"v1"})
raise unless EvidenceOrder.replay(old,from_sources({"a"=>"v2"}))[:trace].empty?
