# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root)
report = JSON.parse(File.read(file))
owner = "::BatchJob"
entry = report["evidence"].find { _1["owner"] == owner }.fetch("producers").first
call = Struct.new(*entry.keys.map(&:to_sym))
seed = call.new(*entry.values)
run = ->(inputs) { RestJob.solve(flow,inputs,[],[],forward:false).first }
expected = {[owner,:rest,:perform]=>"::Coupon"}
raise unless run.call([seed]) == expected
raise unless run.call([]).empty?
{spread:true,receiver_type:"untyped",name:"perform_all_later",
 arguments:[["lvar","(::Coupon | nil)"]],keywords:{x:"::Coupon"},kind:"untyped",reached:[]}.each do |k,v|
  changed = seed.dup
  changed[k] = v
  raise k.to_s unless run.call([seed,changed]).empty?
end
rule = flow.jobs[owner][:rule]
rule[:identity] = false
raise unless run.call([seed]).empty?
rule[:identity] = true
raise unless run.call([seed]) == expected
