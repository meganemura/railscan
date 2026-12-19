# frozen_string_literal: true
require_relative "delivery_positions"
require_relative "job_forward"
require_relative "job_recursive_exits"

root,dir = ARGV
owner = "::NotifyJob"
local = Inventory.measure(root,"#{root}/sig/sigfactory").select { _1[:key].first == owner }
space = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))["namespaces"].find { _1["name"] == "NotifyJob" }
positions = JSON.parse(File.read("#{dir}/report.json")).fetch("positions")
solve = ->(sites,seed) { JobForward.solve(owner,local,space,sites,seed).first }
inputs = solve.call(positions,"::Coupon")
raise unless inputs.size == 4 && solve.call(positions,nil).empty?
extra = positions.find { _1.first.last == "route" }
raise unless solve.call(positions+[extra],"::Coupon").keys == [:bypass?]
cut = positions.reject { _1.first.last == "percent" }
[positions,cut].each_with_index do |sites,i|
  out = JobRecursiveExits.solve(local,sites,inputs.keys).first
  [:route,:retry_route,:encode].each { |name| raise unless out[name] == (i.zero? ? "::Integer" : nil) }
end
ENV["JOB_EMPTY"] = "1"
raise unless JobRecursiveExits.solve(local,positions,inputs.keys).first[:bypass?] == "false | true"
shadow = positions.map { |row| row.first.last == "empty?" ? [row[0],"typed",["::Other#empty?"],"untyped"] : row }
raise if JobRecursiveExits.solve(local,shadow,inputs.keys).first[:bypass?]
