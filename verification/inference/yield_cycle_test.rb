# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterController",:instance,:index] }
positions = JSON.parse(File.read(file))["positions"]
index = Inventory.index(flow.base)
spaces = flow.facts["namespaces"].group_by { _1["name"] }
solve = lambda do |p,models=flow.models,rows=flow.rows|
  updates = {}
  YieldCycle.solve(rows,spaces,p,models,index,updates,[])
  updates
end
raise unless solve.call(positions).values == ["::Coupon | ::Order"]*2
%w[visit_record inspect_record find_each].each do |name|
  raise name unless solve.call(positions.reject { _1.first.last == name }).empty?
end
raise unless solve.call(positions,flow.models - ["::Coupon"]).empty?
entry = flow.rows.find { _1[:key].last == :walk_records }
["visit_record(other)","visit_record(record) if @ready"].each do |expr|
  parsed = Prism.parse("\n" * (entry[:node].location.start_line - 1) + entry[:node].slice.sub("visit_record(record)",expr))
  raise unless parsed.success?
  raise expr unless solve.call(positions,flow.models,flow.rows - [entry] + [entry.merge(node:parsed.value.statements.body.first)]).empty?
end
