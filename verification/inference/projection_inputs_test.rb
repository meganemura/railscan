# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root)
positions = JSON.parse(File.read(file)).fetch("positions")
ENV["PROJECT_YIELD"] = "1"
state,proof = flow.projected(positions,[])
owner = "::DigestBundle"
raise unless state[[owner,:forward,:index]] == "::Order" && state[[owner,:forward,:rank]] == "::Coupon"
raise if state.key?([owner,:projection,[:store_docs!,:write_ids]])
cut = positions.reject { _1.first.last == "select" && _1.last == "::Order::ActiveRecord_Relation" }
reduced = flow.projected(cut,[]).first
raise if reduced.key?([owner,:forward,:index])
raise unless reduced[[owner,:forward,:rank]] == "::Coupon"
space = flow.facts["namespaces"].find { _1["name"] == "DigestBundle" }
space["defined_methods"].find { _1["name"] == "store_docs!" }["visibility"] = "public"
state,proof = flow.projected(positions,[])
raise unless state.empty? && proof.size == 2 && proof.none? { _1[:closed] }
["a = {x: x}; f(x: y, **a)","a = {**other}; f(**a)","a = external; f(**a)"].each do |code|
  prior,send = Prism.parse(code).value.statements.body
  raise if ProjectionInputs.keywords(send,prior)
end
