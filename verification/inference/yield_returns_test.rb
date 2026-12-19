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
outputs = solve.call(positions)
raise unless outputs.size == 4 && outputs.values.uniq == ["::Coupon | ::Order"]
raise unless solve.call(positions,flow.models - ["::Coupon"]).empty?
origin = flow.rows.find { _1[:key].last == :visit_record }
["nil","other","@record","record.to_s"].each do |expr|
  parsed = Prism.parse("\n" * (origin[:node].location.start_line - 1) + origin[:node].slice.sub("return record","return #{expr}"))
  raise unless parsed.success?
  changed = flow.rows - [origin] + [origin.merge(node:parsed.value.statements.body.first)]
  raise expr if solve.call(positions,flow.models,changed).keys.any? { _1[1] == :return }
end
