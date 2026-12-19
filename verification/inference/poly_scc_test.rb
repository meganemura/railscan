# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
storage = DeliveryPositions.declarations(flow.base)
index = Inventory.index(flow.base)
expected = %i[publish forward retry_item optional].to_h do |name|
  [["::RoutingCache",:parametric,name],name == :optional ? "Input?" : "Input"]
end
Dir[File.join(File.dirname(File.dirname(file)), "*", "report.json")].each do |path|
  data = JSON.parse(File.read(path))
  sites = data.fetch("positions")
  existing = {}
  prior = []
  MergeDomains.add(existing,prior,ChainExit.solve(flow.rows,sites,flow.facts.fetch("models"),index,existing),:chain_exit)
  MergeDomains.add(existing,prior,NormalScc.solve(flow.rows,sites,existing,prior.last),:normal_scc)

  solve = ->(calls,rows=flow.rows) { PolyScc.solve(rows,calls,storage,existing) }
  values,trace = solve.call(sites)
  if ENV["POLY_SCC"] == "after"
    saved = data.fetch("evidence").find { _1["group"] == "poly_scc" }
    raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([values.to_a,trace]))
  end
  next unless path == file
  raise values.inspect unless values == expected
  raise unless solve.call(sites,flow.rows.reverse).first == expected
  raise unless solve.call(sites.reject { _1.first.last == "retry_item" }).first.empty?
  raise unless solve.call(sites+sites).first.empty?
  raise unless solve.call(sites.reject { _1.first.last == "publish" }).first == expected.reject { |k,_| k.last == :optional }
  if ENV["POLY_SCC"] == "after"
    index = Inventory.index(File.join(File.dirname(file),"sig"))
    expected.each do |(owner,_,name),value|
      mt = index.fetch([owner,:instance,name]).first.last.overloads.first.method_type
      raise unless mt.type_params.map(&:name) == [:Input] && mt.type.return_type.to_s == value
      raise unless RBS::Types::Variable === mt.type.required_positionals.first.type
    end
  end
end
