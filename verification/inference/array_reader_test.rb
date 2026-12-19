# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
data = JSON.parse(File.read(file))
positions = data["positions"]
flow = DeliveryState.new(root)
key = ["::DiscountNotice",:ivar,:@context]
fields = {key=>"(::Array[::Order])?"}
solve = ->(f,p) { flow.yield_inputs(f,p,[]).first }
raise unless solve.call(fields,positions)[["::DiscountNotice",:forward,:deliver]] == "::Order"
raise unless solve.call({},positions).empty?
raise unless solve.call({key=>"(::Array[::Order?])?"},positions).empty?
%w[attr_reader context deliver].each do |name|
  sites = positions.select { _1.first.first.end_with?("discount_notice.rb") && _1.first.last == name }
  raise unless solve.call(fields,positions-sites).empty?
  raise unless solve.call(fields,positions+sites).empty?
end
