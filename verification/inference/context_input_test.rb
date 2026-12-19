# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterController",:instance,:index] }
positions = JSON.parse(File.read(file))["positions"]
check = lambda do |r,p|
  ContextInput.value(r[:node].body.body.last,r,p,flow.facts["models"])
end
raise unless check.call(row,positions)[:model] == "Customer"
raise if check.call(row,positions.reject { _1.first.last == "find_by" })
["@user = other","@user = nil","touch","return"].each do |stmt|
  src = "\n" * (row[:node].location.start_line - 1) + row[:node].slice.sub("FilterQuery.new","#{stmt}; FilterQuery.new")
  parsed = Prism.parse(src)
  raise unless parsed.success?
  raise stmt if check.call(row.merge(node:parsed.value.statements.body.first),positions)
end
ctor = flow.rows.find { _1[:key] == ["::FilterQuery",:instance,:initialize] }
unknown = [{context:{model:"Customer"}},{context:{literal_nil:true}},{}]
updates = {}
ContextInput.solve(ctor,unknown,[ctor],{},nil,updates,[])
raise unless updates.empty?
