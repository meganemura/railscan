# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterQuery",:instance,:page_count] }
positions = JSON.parse(File.read(file))["positions"]
local = flow.rows.select { _1[:key].take(2) == row[:key].take(2) }
key = ["::FilterQuery",:return,:count]
check = lambda do |rows,p,type|
  updates = {key=>type}
  IntegerJoin.solve(rows,p,updates,[])
  updates[["::FilterQuery",:return,:page_count]]
end
raise unless check.call(local,positions,"(::Integer)?") == "::Integer"
raise if check.call(local,positions,"(::Money)?")
%w[count max_matches per_page].each do |name|
  raise name if check.call(local,positions.reject { _1.first.last == name },"(::Integer)?")
end
["nil","(return nil if @split)","1.5","@total","unknown"].each do |value|
  parsed = Prism.parse("\n" * (row[:node].location.start_line - 1) + row[:node].slice.sub("total = max_matches","total = #{value}"))
  raise unless parsed.success?
  changed = row.merge(node:parsed.value.statements.body.first)
  raise value if check.call(local - [row] + [changed],positions,"(::Integer)?")
end
