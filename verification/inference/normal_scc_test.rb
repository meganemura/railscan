# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
models = flow.facts.fetch("models")
index = Inventory.index(flow.base)
expected = %i[resolve_primary resolve_secondary selected].to_h do |name|
  [["::EditorController",:return,name],"(::Order & ::Order::_Unsaved)?"]
end
Dir[File.join(File.dirname(File.dirname(file)), "*", "report.json")].each do |path|
  data = JSON.parse(File.read(path))
  sites = data.fetch("positions")
  state = {}
  proof = []
  MergeDomains.add(state,proof,ChainExit.solve(flow.rows,sites,models,index,state),:chain_exit)
  solve = lambda do |positions,rows=flow.rows,deps=state|
    NormalScc.solve(rows,positions,deps,proof.last)
  end
  values,trace = solve.call(sites)
  if ENV["NORMAL_SCC"] == "after"
    saved = data.fetch("evidence").find { _1["group"] == "normal_scc" }
    raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([values.to_a,trace]))
  end
  next unless path == file
  raise values.inspect unless values == expected
  raise unless solve.call(sites,flow.rows.reverse).first == values
  raise unless solve.call(sites,flow.rows,{}).first.empty?
  %w[load_record resolve_primary resolve_secondary].each do |id|
    raise unless solve.call(sites.reject { _1.first.last == id }).first.empty?
  end
  gaps = trace.first[:results].to_h { |k,_,g| [k.last,g] }
  raise unless gaps.fetch(:unsafe_primary).any? && gaps.fetch(:unsafe_secondary).any?
  raise unless gaps.fetch(:loop_a).first.first == :ungrounded
  raise if data["state"].any? { |k,_| k.first == "::EditorController" && %w[unsafe_primary unsafe_secondary loop_a loop_b @item].include?(k.last) }
end
