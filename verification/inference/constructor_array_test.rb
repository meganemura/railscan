# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root)
record = JSON.parse(File.read(file))["evidence"].find { _1["owner"] == "::DiscountNotice" && _1["origins"] }
call = Data.define(*record.fetch("calls").first.keys.map(&:to_sym))
calls = record["calls"].map { call.new(**_1.transform_keys(&:to_sym)) }
literal = calls.find { _1.arguments.last.first == "array" }
solve = ->(cs) { flow.constructors(cs,[]).first }
ENV["CTOR_ARRAY"] = "1"
key = ["::DiscountNotice",:constructor,1]
raise unless solve.call(calls)[key] == "::Array[::Order]"
["untyped","::Array[::Order?]","::Array[::Coupon]"].each do |type|
  state = solve.call(calls+[literal.with(arguments:[literal.arguments.first,["array",type]])])
  raise if state[key] || state[["::DiscountNotice",:ivar,:@context]]
  raise unless state[["::DiscountNotice",:constructor,0]] == "::Coupon"
end
assoc = flow.facts["models"].find { _1["name"] == "Coupon" }["associations"].find { _1["name"] == "orders" }
assoc["held"] = true
raise if solve.call(calls)[key]
