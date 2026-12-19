# frozen_string_literal: true
require_relative "delivery_state"
root,report = ARGV
flow = DeliveryState.new(root)
data = JSON.parse(File.read(report))
proof = data["evidence"].find { _1["owner"] == "::BatchJob" }
raw = proof["producers"].first
call = Struct.new(*raw.keys.map(&:to_sym)).new(*raw.values)
positions = data.fetch("positions")
run = ->(p) { SavedDelivery.origin(flow,call,p) }
raise unless run.call(positions).fetch(:model) == "::Order"
%w[orders build].each do |method|
  raise if run.call(positions.reject { _1.first.last == method })
end
raise if run.call(positions.map { |loc,k,decl,t| [loc,k,decl,loc.last == "build" ? "::Array[::Order]" : t] })
edge = flow.facts.fetch("models").find { _1["name"] == "Coupon" }.fetch("associations").find { _1["name"] == "orders" }
{"held"=>true,"scoped"=>true,"model"=>"Money","collection"=>false}.each do |k,v|
  original = edge[k]
  edge[k] = v
  raise if run.call(positions)
  edge[k] = original
end
raise unless run.call(positions).fetch(:model) == "::Order"
sig = File.read(File.join(File.dirname(report),"sig/batch_job.rbs"))
raise unless sig.include?("def deliver: ((::Order) coupon, untyped context)")
raise unless sig.include?("def notify: ((::Order) coupon)")
