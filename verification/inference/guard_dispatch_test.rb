# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterController",:instance,:index] }
positions = JSON.parse(File.read(file))["positions"]
ENV["GUARD_DISPATCH"] = "1"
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
masked = positions.map { |r| r[2] == ["::Coupon#notify!"] ? [r.first,"untyped",nil,"untyped"] : r }
raise if masked == positions
raise unless solve.call(masked) == solve.call(positions)
raise unless solve.call(positions.reject { _1[2] == ["::Coupon#notify!"] }).empty?
src = flow.rows.find { _1[:key] == ["::OtherAlert",:singleton,:route] }
["other.is_a?(Coupon)", "value.is_a?(Object)", "value.present?", "value.is_a?(Coupon) && mutate"].each do |guard|
  ast = Prism.parse(src[:node].slice.sub("value.is_a?(Coupon)",guard))
  raise unless ast.success?
  changed = src.merge(node:ast.value.statements.body.first)
  op = changed[:node].body.body.first.statements.body.first
  raise guard if GuardDispatch.exclude(changed,op,[nil,"untyped",nil],flow.models,flow.rows)
end
