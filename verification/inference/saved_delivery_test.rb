# frozen_string_literal: true
require_relative "delivery_state"
root,report = ARGV
flow = DeliveryState.new(root)
data = JSON.parse(File.read(report))
proof = data["evidence"].find { _1["owner"] == "::BatchJob" }
raw = proof["producers"].first
call = Struct.new(*raw.keys.map(&:to_sym)).new(*raw.values)
source = flow.rows.find { _1[:key] == ["::EnqueueBatch",:instance,:submit] }
original = source[:node]
derive = -> { SavedDelivery.origin(flow,call,data["positions"]) }
raise unless derive.call.fetch(:model) == "::Coupon"
raise if SavedDelivery.origin(flow,call,[])
changes = [
  ["if @record.save","unless @record.save"],
  ["if @record.save","if @record.valid?"],
  ["if @record.save","if @record.save; @record = nil"],
  ["if @record.save","if @record.save; instance_variable_set(:@record, nil)"],
  ["@record = Coupon.new","@record = Coupon.new if @flag"],
  ["perform_later(@record)","perform_later(@other)"]
]
changes.each do |a,b|
  parsed = Prism.parse(File.read(File.join(root,source[:path])).sub(a,b))
  raise unless parsed.success?
  source[:node] = parsed.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :submit }
  raise b if derive.call
end
source[:node] = original
call.arguments = [["ivar","(::Money | nil)"]]
raise if derive.call
