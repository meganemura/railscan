# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
data = JSON.parse(File.read(file))
positions = data.fetch("positions")
flow = DeliveryState.new(root)
owner = "::DiscountNotice"
fields = {[owner,:ivar,:@context]=>"(::Array[::Order])?"}
solve = ->(p) { flow.yield_inputs(fields,p,[]).first }
baseline = solve.call(positions)
raise unless baseline.size == 6 && baseline[[owner,:return,:deliver]] == "::Order::Id | nil"
edges = positions.select { _1.first.last == "deliver" }
raise unless edges.size == 3
edges.each do |call|
  raise unless solve.call(positions-[call]).empty?
  raise unless solve.call(positions+[call]).empty?
  loc,k,decl,type = call
  path,start,finish,name = loc
  shift = [path,start.merge("column"=>start["column"]+1),finish,name]
  raise unless solve.call(positions-[call]+[[shift,k,decl,type]]).empty?
end
# Replace the second block's argument at the same source location.
# A private call that cannot be tied to its yield blocks the whole SCC.
row = flow.rows.find { _1[:key] == [owner,:instance,:redispatch] }
old = row[:node]
["Coupon.new","unknown_value","nil"].each do |expr|
  code = File.read(File.join(root,row[:path])).sub("deliver(retry_item)","deliver(#{expr})")
  ast = Prism.parse(code)
  raise unless ast.success?
  row[:node] = ast.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :redispatch }
  raise unless solve.call(positions).empty?
end
row[:node] = old
raise unless solve.call(positions) == baseline
