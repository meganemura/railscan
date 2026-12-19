# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
models = flow.facts.fetch("models")
index = Inventory.index(flow.base)
type = "::Order & ::Order::_Unsaved"
expected = %i[load_record sync present guarded_record].to_h do |name|
  [["::EditorController",:return,name], name == :guarded_record ? "(#{type})?" : type]
end
Dir[File.join(File.dirname(File.dirname(file)), "*", "report.json")].each do |path|
  data = JSON.parse(File.read(path))
  sites = data.fetch("positions")
  solve = ->(calls,boot=models,rows=flow.rows,contracts=index) { ChainExit.solve(rows,calls,boot,contracts,{}) }
  claims,proof = solve.call(sites)
  if ENV["CHAIN_EXIT"] == "after"
    saved = data.fetch("evidence").find { _1["group"] == "chain_exit" }
    raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([claims.to_a,proof]))
  end
  next unless path == file
  raise claims.inspect unless claims == expected
  raise unless proof.map { _1[:depth] }.sort == [0,1,1,2]
  raise unless solve.call(sites,models,flow.rows.reverse).first == claims
  raise unless solve.call(sites,[]).first.empty?
  raise unless solve.call(sites,models,flow.rows,{}).first.empty?
  raise unless solve.call(sites.reject { _1.first.last == "first_or_initialize" }).first.empty?
  cut = solve.call(sites.reject { _1.first.last == "sync" }).first
  raise unless cut == expected.reject { |k,_| k.last == :present }
  raise unless solve.call(sites + sites).first.empty?
  raise if data["state"].any? { |k,_| k.first == "::EditorController" && %w[current detached loop_a loop_b @item].include?(k.last) }
end
