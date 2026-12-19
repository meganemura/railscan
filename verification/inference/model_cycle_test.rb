# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterController",:instance,:index] }
positions = JSON.parse(File.read(file))["positions"]
solve = lambda do |p,models|
  out = {}
  ModelCycle.solve(flow.rows,p,models,out,[])
  out.select { |(owner,_,name),_| owner == "::FilterQuery" && [:selected_model,:next_model].include?(name) }
end
result = solve.call(positions,flow.models)
raise unless result.size == 2 && result.values.uniq == ["singleton(::Coupon) | singleton(::Order)"]
%w[selected_model next_model].each do |name|
  raise name unless solve.call(positions.reject { _1.first.last == name },flow.models).empty?
end
raise unless solve.call(positions,flow.models - ["::Coupon"]).empty?
raise unless solve.call(positions,[]).empty?
