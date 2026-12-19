# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
data = JSON.parse(File.read(file))
models = flow.facts.fetch("models")
positions = data.fetch("positions")
inputs = {["::TypedId::Type",:return,:deserialize]=>"::TypedId?"}
state = {}
proof = []
MergeDomains.add(state,proof,GroupTap.solve(flow.rows,models,positions,inputs),:group_tap)
solve = ->(sites,values,group) { GroupLookup.solve(flow.rows,sites,values,group).first }
expected = %i[total_for custom_for by_key].to_h { |name| [["::GroupedTotals",:return,name],"::Integer"] }
group = proof.last
raise unless solve.call(positions,state,group) == expected
raise unless solve.call([],state,group).empty?
raise unless solve.call(positions,state,group.merge(conflicts:[:counts])).empty?
raise unless solve.call(positions,state,group.merge(origins:[])).empty?
raise unless solve.call(positions,state.reject { |k,_| k.last == :opaque },group) == expected.reject { |k,_| k.last == :custom_for }
actual = data["state"].to_h
expected.each { |k,v| raise unless actual[k.map(&:to_s)] == v } if ENV["GROUP_LOOKUP"] == "after"
if ENV["GROUP_LOOKUP"] == "after"
  Dir[File.join(File.dirname(File.dirname(file)), "*", "report.json")].each do |path|
    step = JSON.parse(File.read(path))
    sites = step.fetch("positions")
    witness = step.fetch("evidence").find { _1["group"] == "group_lookup" }
    upstream = step["evidence"].find { _1["group"] == "group_tap" }
    deps = step.fetch("updated").select { |k,_| k[1] == "return" }.to_h { |(owner,kind,name),value| [[owner,kind.to_sym,name.to_sym],value] }
    values,origins = GroupTap.solve(flow.rows,models,sites,deps)
    raise unless upstream.values_at("claims","origins") == JSON.parse(JSON.generate([values.to_a,origins]))
    values2,proof2 = GroupLookup.solve(flow.rows,sites,values,{claims:values.to_a,origins:,conflicts:[]})
    raise unless witness.values_at("claims","origins") == JSON.parse(JSON.generate([values2.to_a,proof2]))
  end
end
