# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterController",:instance,:index] }
positions = JSON.parse(File.read(file))["positions"]
ENV["DISJOINT_INPUTS"] = "1"
solve = lambda do |p|
  updates = {}
  ClassInputs.solve(flow.rows,flow.models,p,updates,[],{["::AlertJob",:arg,0]=>"::Coupon"})
  updates.select { |(owner,_,key),_| owner == "::Alert" && key.first == :notify! }
end
raise unless solve.call(positions).values.sort == ["::Coupon | ::Order","::String"]
[["untyped",nil],["typed",["::OtherAlert.notify!","::Alert.notify!"]],["typed",["::Missing.notify!"]]].each do |kind,decl|
  changed = positions.map { |r| r[2] == ["::OtherAlert.notify!"] ? [r.first,kind,decl,r.last] : r }
  raise unless solve.call(changed).empty?
end
