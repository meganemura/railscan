# frozen_string_literal: true
require_relative "delivery_state"
out = ARGV.fetch(0)
root = "#{out}/overlay"
flow = DeliveryState.new(root,controllers:true)
models = flow.facts.fetch("models")
%w[scarp steep].each do |checker|
  load_final = lambda do |mode|
    path = Dir["#{out}/#{checker}-#{mode}/*/report.json"].max_by { |f| File.basename(File.dirname(f)).to_i }
    data = JSON.parse(File.read(path))
    raise unless data["state"] == data["updated"]
    data
  end
  control,raw,projection = %w[control after projection].map(&load_final)
  raise unless control["notes"] == projection["notes"] && control["positions"] == projection["positions"]
  raise unless control["state"] - projection["state"] == []
  methods = (raw["state"] - control["state"]).reject { |k,_| k[1] == "ivar" }
  raise unless methods.size == 4 && (projection["state"] - control["state"]).to_h == methods.to_h
  Dir["#{out}/#{checker}-projection/*/report.json"].each do |path|
    step = JSON.parse(File.read(path))
    sites = step.fetch("positions")
    deps = step.fetch("updated").select { |k,_| k[1] == "return" }.to_h { |(owner,kind,name),value| [[owner,kind.to_sym,name.to_sym],value] }
    state = {}
    proof = []
    MergeDomains.add(state,proof,GroupTap.solve(flow.rows,models,sites,deps),:group_tap)
    solve = ->(boot) { GroupProjection.solve(root,flow.rows,flow.instance_variable_get(:@spaces),flow.instance_variable_get(:@storage),sites,state,proof.last,boot) }
    values,trace = solve.call(models)
    saved = step.fetch("evidence").find { _1["group"] == "group_projection" }
    raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([values.to_a,trace]))
    raise if solve.call([]).first.keys.any? { %i[visible count_for].include?(_1.last) }
  end
  puts "#{checker}: #{methods.size} methods; raw additional diagnostics #{(raw['notes'] - control['notes']).size}"
end
