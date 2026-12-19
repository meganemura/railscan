# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterController",:instance,:index] }
positions = JSON.parse(File.read(file))["positions"]
slot = ["::AlertJob",:arg,0]
solve = lambda do |delivery|
  updates = {}
  ClassInputs.solve(flow.rows,flow.models,positions,updates,[],delivery)
  updates
end
record = ["::Alert",:class_arg,[:notify!,0]]
reason = ["::Alert",:class_arg,[:notify!,1]]
flagged = ["::Alert",:class_arg,[:notify_flagged,0]]
out = solve.call({slot=>"::Coupon"})
raise unless out[record] == "::Coupon | ::Order" && out[flagged] == "::Coupon"
[{}, {slot=>"::Money?"}, {slot=>"untyped"}].each do |delivery|
  held = solve.call(delivery)
  raise unless held[reason] == "::String" && !held[record] && !held[flagged]
end
