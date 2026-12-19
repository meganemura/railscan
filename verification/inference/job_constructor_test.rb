# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root)
record = JSON.parse(File.read(file))["evidence"].find { _1["owner"] == "::DiscountNotice" && _1["origins"] }
call = Data.define(*record.fetch("calls").first.keys.map(&:to_sym))
calls = record["calls"].map { call.new(**_1.transform_keys(&:to_sym)) }
arg = calls.find { _1.arguments.first.first == "lvar" }
solve = ->(cs) { flow.constructors(cs,[]).first }
raise unless solve.call(calls)[["::DiscountNotice",:constructor,0]] == "::Coupon"
raise unless solve.call(calls.take(1)).empty?
["untyped","::Order","(::Coupon | nil)"].each do |type|
  result = solve.call(calls+[arg.with(arguments:[["lvar",type]])])
  raise [type,result].inspect unless result.empty?
end
raise unless solve.call(calls+[arg.with(spread:"splat")]).empty?
raise unless solve.call(calls+[arg.with(kind:"error")]).empty?
raise unless solve.call(calls+[arg.with(arguments:[["self","self"]])]).empty?
raise unless solve.call(calls+[arg.with(receiver:"lvar",receiver_type:"untyped",reached:[])]).empty?
