# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
data = JSON.parse(File.read(file))
positions = data["positions"]
flow = DeliveryState.new(root)
owner = "::DiscountNotice"
fields = {[owner,:ivar,:@context]=>"(::Array[::Order])?"}
solve = ->(p) { flow.yield_inputs(fields,p,[]).first }
full = solve.call(positions)
raise unless full[[owner,:return,:deliver]] == "::Order::Id | nil"
raise unless full[[owner,:return,:stop?]] == "false | true"
cut = solve.call(positions.reject { _1.first.last == "id" })
raise if cut[[owner,:return,:deliver]] || cut[[owner,:return,:stamp]]
raise unless cut[[owner,:return,:stop?]] == "false | true"
external = positions.find { _1.first.last == "deliver" }
raise unless solve.call(positions+[external]).empty?
