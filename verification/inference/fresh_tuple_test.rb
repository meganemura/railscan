# frozen_string_literal: true
require_relative "delivery_state"
flow = DeliveryState.new(ARGV.first,controllers:true)
report = JSON.parse(File.read(ARGV.last))
sites = report["positions"]
inputs = {}
report["state"].each do |(owner,kind,index),type|
  next unless kind == "class_arg"
  inputs[[owner,:class_arg,[index.first.to_sym,index.last]]] = type
end
run = ->(p) { FreshTuple.solve(flow.rows,p,inputs).first }
baseline = run.call(sites)
raise unless baseline.size == 7 && baseline.values.uniq == ["[(::Coupon | ::Order), (::String)]"]
raise unless run.call(sites.reject { _1.first.last == "notify!" }).size == 1
raise unless run.call(sites.reject { _1.first.last == "notify_flagged" }).size == 6
reason = ["::Alert",:class_arg,[:notify!,1]]
inputs[reason] = "untyped"
raise unless run.call(sites).empty?
inputs.delete(reason)
raise unless run.call(sites).empty?
