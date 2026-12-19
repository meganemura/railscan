# frozen_string_literal: true
require_relative "delivery_state"
out = ARGV.fetch(0)
root = "#{out}/overlay"
flow = DeliveryState.new(root,controllers:true)
models = flow.facts.fetch("models")
key = ["::TotalsController",:return,:hydrate]
expected = {key=>"(::Hash[::Integer?, ::Integer])?"}
%w[scarp steep].each do |checker|
  files = Dir["#{out}/#{checker}-direct/*/report.json"]
  raise if files.empty?
  files.each do |file|
    data = JSON.parse(File.read(file))
    sites = data.fetch("positions")
    deps = data.fetch("updated").select { |k,_| k[1] == "return" }.to_h { |(owner,kind,name),value| [[owner,kind.to_sym,name.to_sym],value] }
    state = {}
    proof = []
    MergeDomains.add(state,proof,GroupTap.solve(flow.rows,models,sites,deps),:group_tap)
    tap = proof.last
    MergeDomains.add(state,proof,GroupProjection.solve(root,flow.rows,flow.instance_variable_get(:@spaces),flow.instance_variable_get(:@storage),sites,state,tap,models,join:true),:group_projection)
    MergeDomains.add(state,proof,AssignmentExit.solve(flow.rows,proof.last),:assignment_exit)
    claims,trace = AssignmentExit.direct(flow.rows,sites,state,tap)
    saved = data.fetch("evidence").find { _1["group"] == "direct_exit" }
    raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([claims.to_a,trace]))
    next unless data["state"] == data["updated"]
    raise claims.inspect unless claims == expected
    raise unless deps[key] == expected[key]
    raise unless AssignmentExit.direct(flow.rows,[],state,tap).first.empty?
    raise unless AssignmentExit.direct(flow.rows,sites,state.reject { |k,_| k.last == :counts },tap).first.empty?
    raise if data["state"].any? { |k,_| k.first == key.first && %w[@mixed_counts mixed uncertain].include?(k.last) }
  end
end
