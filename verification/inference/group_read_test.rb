# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
models = flow.facts.fetch("models")
Dir[File.join(File.dirname(File.dirname(file)), "*", "report.json")].each do |path|
  step = JSON.parse(File.read(path))
  sites = step.fetch("positions")
  deps = step.fetch("updated").select { |k,_| k[1] == "return" }.to_h { |(owner,kind,name),value| [[owner,kind.to_sym,name.to_sym],value] }
  state = {}
  proof = []
  MergeDomains.add(state,proof,GroupTap.solve(flow.rows,models,sites,deps),:group_tap)
  MergeDomains.add(state,proof,GroupStorage.solve(root,flow.rows,flow.instance_variable_get(:@spaces),flow.instance_variable_get(:@storage),sites,state,proof.last,models),:group_storage)
  solve = ->(positions,group) { GroupRead.solve(flow.rows,positions,state,group) }
  values,origins = solve.call(sites,proof.last)
  raise unless solve.call([],proof.last).first.empty?
  raise unless solve.call(sites,proof.last.merge(origins:[])).first.empty?
  expected = {["::TotalsController",:return,:count_for]=>"::Integer",["::TotalsController",:return,:optional]=>"::Integer?"}
  if path == file
    raise values.inspect unless values == expected
    expected.each { |k,v| raise unless step["state"].to_h[k.map(&:to_s)] == v } if ENV["GROUP_READ"] == "after"
  end
  if ENV["GROUP_READ"] == "after"
    witness = step["evidence"].find { _1["group"] == "group_read" }
    raise unless witness.values_at("claims","origins") == JSON.parse(JSON.generate([values.to_a,origins]))
  end
end
