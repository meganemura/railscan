# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterQuery",:instance,:grouped] }
positions = JSON.parse(File.read(file))["positions"]
check = ->(p) { TotalCount.classify(row,:@results_count,flow.facts["models"],p,boot) }
raise unless check.call(positions).last[:edges].size == 2
%w[billing group joins!].each do |name|
  raise name if check.call(positions.reject { _1.first.last == name })
end
src = "\n" * (row[:node].location.start_line - 1) + row[:node].slice
["query = other","query = nil","query = query.first","query = query.where()","pass(query)"].each do |extra|
  parsed = Prism.parse(src.sub("query = query.group(:status)",extra))
  raise unless parsed.success?
  altered = row.merge(node:parsed.value.statements.body.first)
  raise extra if TotalCount.classify(altered,:@results_count,flow.facts["models"],positions,boot)
end
