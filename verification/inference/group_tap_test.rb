# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
positions = JSON.parse(File.read(file)).fetch("positions")
models = flow.facts.fetch("models")
rows = flow.rows.select { _1[:key].first == "::GroupedTotals" }
run = ->(p) { GroupTap.solve(rows,models,p).first }
nullable = ["::GroupedTotals",:return,:counts]
strict = ["::GroupedTotals",:return,:by_quantity]
raise unless run.call(positions) == {nullable=>"::Hash[::Integer?, ::Integer]",strict=>"::Hash[::Integer, ::Integer]"}
raise unless run.call([]).empty?
row = rows.find { _1[:key].last == :counts }
original = row[:node]
source = File.read(File.join(root,row[:path]))
["totals.default = nil","break 1","other.default = 0","totals.clear","totals.default = 0; return 2"].each do |bad|
  ast = Prism.parse(source.sub("totals.default = 0",bad))
  raise unless ast.success?
  row[:node] = ast.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :counts }
  raise bad if run.call(positions).key?(nullable)
end
row[:node] = original
models.fetch(models.index { _1["name"] == "Order" })["attributes"].find { _1["name"] == "coupon_id" }["reads"] = "::Money?"
raise if run.call(positions).key?(nullable)
