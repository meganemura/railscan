# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
data = JSON.parse(File.read(file))
models = flow.facts.fetch("models")
key = ["::GroupedTotals",:return,:opaque]
source = ["::TypedId::Type",:return,:deserialize]
positions = data.fetch("positions")
inputs = {source=>"::TypedId?"}
solve = ->(deps) { GroupTap.solve(flow.rows,models,positions,deps).first }
baseline = solve.call({})
raise if baseline.key?(key)
raise unless solve.call(inputs) == baseline.merge(key=>"::Hash[::TypedId?, ::Integer]")
raise unless data["state"].to_h[key.map(&:to_s)] == solve.call(inputs)[key]
["untyped","::TypedId","::Hash[untyped, untyped]"].each do |bad|
  raise if solve.call({source=>bad}).key?(key)
end
column = models.find { _1["name"] == "Order" }["attributes"].find { _1["name"] == "customer_id" }
column["type"] = "Changed::Decoder"
raise if solve.call(inputs).key?(key)
column["type"] = "TypedId::Type"
column["reads"] = "::Money?"
raise if solve.call(inputs).key?(key)
column["reads"] = nil
order = models.find { _1["name"] == "Order" }
order["associations"] = [{"name"=>"customer_id"}]
raise if solve.call(inputs).key?(key)
