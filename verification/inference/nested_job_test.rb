# frozen_string_literal: true
require_relative "delivery_state"
root,report = ARGV
flow = DeliveryState.new(root)
data = JSON.parse(File.read(report))
proof = data["evidence"].find { _1["owner"] == "::BatchJob" }
rows = (proof.fetch("producers") + proof.fetch("edges").flat_map { _1[2] }).uniq
calls = rows.map { |r| Struct.new(*r.keys.map(&:to_sym)).new(*r.values) }
positions = data["positions"]
solve = ->(edges,public_edges) { RestJob.solve(flow,edges,[],positions,forward:public_edges).first }
owner = "::BatchJob"
first = [owner,:forward,:deliver]
second = [owner,:positional,[:deliver,1]]
raise unless solve.call(calls,false) == {[owner,:rest,:perform]=>"::Order"}
raise unless solve.call(calls,true).fetch(second) == "::LineItem"
delivery = calls.find { _1.name == "deliver" }
["untyped","(::LineItem | nil)","(::Money | nil)"].each do |other|
  delivery.arguments.last[1] = other
  state = solve.call(calls,true)
  raise unless state[first] == "::Order" && !state.key?(second)
end
delivery.spread = true
raise if solve.call(calls,true).key?(first)
# No producer may be dropped to recover a seed.
raise unless solve.call(calls.reject { _1.name == "perform_later" },true).empty?
