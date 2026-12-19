# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
positions = JSON.parse(File.read(file)).fetch("positions")
flow = DeliveryState.new(root)
owner = "::DiscountNotice"
fields = {[owner,:ivar,:@context]=>"(::Array[::Order])?"}
row = flow.rows.find { _1[:key] == [owner,:instance,:dispatch] }
initial = File.read(File.join(root,row[:path]))
solve = -> { flow.yield_inputs(fields,positions,[]).first }
reference = solve.call
raise unless reference.size == 6
[
  ["left << row","left << nil"],
  ["right << row","right << Coupon.new"],
  ["row.persisted?","left.pop"],
  ["row.persisted?","(row = nil)"],
  ["right = []","right = left"],
  ["left.each","right << nil\n    left.each"],
  ["|item| deliver(item)","|item| deliver(row)"]
].each do |before,after|
  ast = Prism.parse(initial.sub(before,after))
  raise unless ast.success?
  row[:node] = ast.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :dispatch }
  raise before unless PartitionInputs.roots(row,:context,positions).empty? && solve.call.empty?
end
