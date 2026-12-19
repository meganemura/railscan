# frozen_string_literal: true
require_relative "delivery_state"
out = ARGV.fetch(0)
flow = DeliveryState.new("#{out}/overlay",controllers:true)
storage = DeliveryPositions.declarations(flow.base)
%w[scarp steep].each do |checker|
  paths = Dir["#{out}/#{checker}-uses/*/report.json"]
  raise if paths.empty?
  paths.each do |path|
    data = JSON.parse(File.read(path))
    sites = data.fetch("positions")
    state = {}
    proof = []
    MergeDomains.add(state,proof,PolyScc.solve(flow.rows,sites,storage,state),:poly_scc)
    values,trace = PolyCall.solve(flow.rows,sites,state,proof.last)
    saved = data["evidence"].find { _1["group"] == "poly_call" }
    raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([values.to_a,trace]))
    next unless data["state"] == data["updated"]
    expected = {from_string:"::String",from_number:"::Integer"}.transform_keys { ["::RoutingCache",:return,_1] }
    raise unless values == expected
    raise unless PolyCall.solve(flow.rows,sites,{},proof.last).first.empty?
    raise unless PolyCall.solve(flow.rows,[],state,proof.last).first.empty?
    raise unless PolyCall.solve(flow.rows,sites,state,proof.last.merge(conflicts:[:publish])).first.empty?
    expected.each { |key,t| raise unless data["state"].to_h[key.map(&:to_s)] == t }
  end
end
