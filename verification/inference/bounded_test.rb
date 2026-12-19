# frozen_string_literal: true
require_relative "delivery_state"

root,before,after = ARGV
flow = DeliveryState.new(root,controllers:true)
prior,current = [before,after].map { JSON.parse(File.read(_1)) }
raise unless prior["summary"] == current["summary"] && prior["notes"] == current["notes"]
raise unless prior["positions"].size == current["positions"].size
changes = prior["positions"].zip(current["positions"]).filter_map do |a,b|
  next if a == b
  raise unless a.take(3) == b.take(3) && a.last == "[(::Coupon | ::Order), ::String]"
  b.last
end
raise unless changes.tally == {"[::Order, ::String]"=>2,"[::Coupon, ::String]"=>5}
inputs = {}
current.fetch("state").each do |(owner,kind,index),type|
  next unless kind == "class_arg"
  inputs[[owner,:class_arg,[index.first.to_sym,index.last]]] = type
end
derive = -> { FreshTuple.solve(flow.rows,current["positions"],inputs).first }
ENV["TUPLE_BOUND"] = "1"
key = ["::Alert",:fresh_tuple,[:singleton,:notify_order]]
raise unless derive.call[key] == "[(::Order), (::String)]"
inputs.delete(["::Alert",:class_arg,[:notify_order,0]])
raise unless derive.call[key] == "[(::Coupon | ::Order), (::String)]"
inputs.delete(["::Alert",:class_arg,[:notify!,0]])
raise unless derive.call.empty?
