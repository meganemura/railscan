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
solve = ->(sites,values,boot=models) { GroupStorage.solve(root,flow.rows,flow.instance_variable_get(:@spaces),flow.instance_variable_get(:@storage),sites,values,proof.last,boot) }
claims,origins = solve.call(positions,state)
expected = {}
{visible:[:@visible_counts,:summary_for],custom:[:@opaque_counts,:opaque]}.each do |reader,(name,target)|
  type = "(#{state.fetch([target == :summary_for ? "::Order" : "::GroupedTotals",:return,target])})?"
  expected[["::TotalsController",:return,reader]] = expected[["::TotalsController",:ivar,name]] = type
end
raise claims.inspect unless claims == expected
raise unless solve.call([],state).first.empty? && solve.call(positions,{}).first.empty?
without = expected.reject { |k,_| [:visible,:@visible_counts].include?(k.last) }
raise unless solve.call(positions,state,models.reject { _1["name"] == "Order" }).first == without
raise unless solve.call(positions.reject { _1.first.last == "first_or_initialize" },state).first == without
if ENV["GROUP_STORAGE"] == "after"
  witness = data["evidence"].find { _1["group"] == "group_storage" }
  raise unless witness.values_at("claims","origins") == JSON.parse(JSON.generate([claims.to_a,origins]))
  expected.each { |k,v| raise unless data["state"].to_h[k.map(&:to_s)] == v }
end
if ENV["GROUP_FACTORY"] == "after"
  Dir[File.join(File.dirname(File.dirname(file)), "*", "report.json")].each do |path|
    step = JSON.parse(File.read(path))
    sites = step.fetch("positions")
    deps = step.fetch("updated").select { |k,_| k[1] == "return" }.to_h { |(owner,kind,name),value| [[owner,kind.to_sym,name.to_sym],value] }
    values,roots = GroupTap.solve(flow.rows,models,sites,deps)
    upstream = step["evidence"].find { _1["group"] == "group_tap" }
    raise unless upstream.values_at("claims","origins") == JSON.parse(JSON.generate([values.to_a,roots]))
    group = {claims:values.to_a,origins:roots,conflicts:[]}
    fields,records = GroupStorage.solve(root,flow.rows,flow.instance_variable_get(:@spaces),flow.instance_variable_get(:@storage),sites,values,group,models)
    saved = step["evidence"].find { _1["group"] == "group_storage" }
    raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([fields.to_a,records]))
  end
end
