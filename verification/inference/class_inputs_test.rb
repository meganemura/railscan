# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterController",:instance,:index] }
positions = JSON.parse(File.read(file))["positions"]
solve = lambda do |p,models=flow.models|
  updates = {}
  ClassInputs.solve(flow.rows,models,p,updates,[])
  updates.select { |key,_| key.first == "::Alert" }
end
record = ["::Alert",:class_arg,[:notify!,0]]
reason = ["::Alert",:class_arg,[:notify!,1]]
out = solve.call(positions)
raise unless out.size == 4 && out[record] == "::Coupon | ::Order" && out[reason] == "::String"
%w[notify_order notify_coupon find_each].each do |name|
  changed = solve.call(positions.reject { _1.first.last == name })
  raise name if changed[record] || changed[reason] != "::String"
end
raise if solve.call(positions,flow.models - ["::Order"])[record]
raise if solve.call(positions.reject { _1.first.last == "notify!" })[reason]
