# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
data = JSON.parse(File.read(file))
models = flow.facts.fetch("models")
positions = data.fetch("positions")
inputs = data.fetch("updated").select { |k,_| k[1] == "return" }.to_h { |(owner,kind,name),value| [[owner,kind.to_sym,name.to_sym],value] }
state = {}
proof = []
MergeDomains.add(state,proof,GroupTap.solve(flow.rows,models,positions,inputs),:group_tap)
solve = ->(sites,values) { GroupStorage.solve(root,flow.rows,flow.instance_variable_get(:@spaces),flow.instance_variable_get(:@storage),sites,values,proof.last) }
claims,origins = solve.call(positions,state)
expected = {}
{visible:[:@visible_counts,:counts],custom:[:@opaque_counts,:opaque]}.each do |reader,(name,target)|
  type = "(#{state.fetch(["::GroupedTotals",:return,target])})?"
  expected[["::TotalsController",:return,reader]] = expected[["::TotalsController",:ivar,name]] = type
end
raise claims.inspect unless claims == expected
raise unless solve.call([],state).first.empty? && solve.call(positions,{}).first.empty?
if ENV["GROUP_STORAGE"] == "after"
  witness = data["evidence"].find { _1["group"] == "group_storage" }
  raise unless witness.values_at("claims","origins") == JSON.parse(JSON.generate([claims.to_a,origins]))
  expected.each { |k,v| raise unless data["state"].to_h[k.map(&:to_s)] == v }
end
