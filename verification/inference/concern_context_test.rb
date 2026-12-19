# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterController",:instance,:index] }
positions = JSON.parse(File.read(file))["positions"]
check = lambda do |rows,p|
  ConcernContext.value(row[:node].body.body.last,row,p,flow.facts["models"],rows,flow.facts["namespaces"].group_by { _1["name"] })
end
raise unless check.call(flow.rows,positions)[:model] == "Customer"
raise if check.call(flow.rows,positions.reject { _1.first.last == "find_by" })
["@user = other","@user ||= nil","instance_variable_set(:@user, other)"].each do |stmt|
  parsed = Prism.parse("def replace; #{stmt}; end")
  raise unless parsed.success?
  raise stmt if check.call(flow.rows + [row.merge(node:parsed.value.statements.body.first)],positions)
end
