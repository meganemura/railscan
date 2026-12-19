require_relative "internal_premises"
def data(*rows)
  {"boot"=>"boot","sources"=>{"file"=>"sha"},"evidence"=>rows}
end
def row(name,type)
  {"key"=>["Owner","instance",name],"boot"=>"boot","origin"=>{},"after"=>"() -> "+type}
end
leaf = row("read","(::Model | nil)")
result = row("test","bool")
reference = {"name"=>"read","declared"=>"::Owner","result"=>"::Model | nil"}
result["origin"]["observation"] = {"sites"=>[{"receiver"=>[reference]}]}
view = data(result)
g,v = InternalPremises.graph(view,data(leaf,row("unused","bool")))
raise unless g.size == 2 && InternalPremises.replay(g,g,v)[:public_held].empty?
[[],[leaf.merge("origin"=>{"revision"=>2})]].each do |rows|
  changed,_ = InternalPremises.graph(view,data(*rows))
  raise unless InternalPremises.replay(g,changed,v)[:public_held] == [result["key"]]
end
begin
  InternalPremises.graph(view,data(row("read","::Model")))
  raise "accepted mismatched premise"
rescue RuntimeError => e
  raise unless e.message.start_with?("stale declaration")
end
puts "internal premise replay OK"
