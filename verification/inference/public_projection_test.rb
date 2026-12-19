# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root)
positions = JSON.parse(File.read(file))["positions"]
state,proof = flow.contexts(positions)
owner = "::PublicBundle"
rates = [owner,:return,:rates]
dates = [owner,:return,:dates]
raise unless state == {rates=>"::Array[::Integer]",dates=>"::Array[::Date?]"}
raise unless proof.find { _1[:caller].last == :missing }[:reason] == "not selected"
raise unless proof.find { _1[:caller].last == :labels }[:reason]
without = positions.reject { |_,_,decl,_| decl == ["::PublicBundle#values"] }
raise unless flow.contexts(without).first == {dates=>state[dates]}
fact = flow.facts["models"].find { _1["name"] == "Coupon" }["attributes"].find { _1["name"] == "percent" }
fact["null"] = true
raise unless flow.contexts(positions).first == {dates=>state[dates]}
