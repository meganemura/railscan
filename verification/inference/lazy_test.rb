# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterQuery",:instance,:count] }
positions = JSON.parse(File.read(file))["positions"]
local = flow.rows.select { _1[:key].take(2) == row[:key].take(2) }
check = ->(reader,rows=local) { LazyReader.summarize(reader,:@results_count,rows) }
raise unless check.call(row)
raise if check.call(row,local + local)
["return nil","other.grouped","grouped { return nil }","@results_count = nil","unknown"].each do |extra|
  parsed = Prism.parse(row[:node].slice.sub("grouped",extra))
  raise unless parsed.success?
  raise extra if check.call(row.merge(node:parsed.value.statements.body.first))
end
