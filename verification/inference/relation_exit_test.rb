# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
boot = RelationCount.load_boot(root)
row = flow.rows.find { _1[:key] == ["::FilterController",:instance,:index] }
positions = JSON.parse(File.read(file))["positions"]
solve = lambda do |p|
  out = {}
  ModelCycle.solve(flow.rows,p,flow.models,out,[])
  RelationExit.solve(flow.rows,p,out,[])
  out.select { |(owner,_,name),_| owner == "::FilterQuery" && [:invalidate,:empty_set].include?(name) }
end
raise unless solve.call(positions).size == 2
raise unless solve.call(positions.reject { _1.first.last == "next_model" }).empty?
changed = positions.map { |r| r.first.last == "none" ? [r[0],r[1],r[2].take(1),r[3]] : r }
raise unless solve.call(changed).empty?
changed = positions.map { |r| r.first.last == "none" ? [r[0],r[1],r[2],"::Money?"] : r }
raise unless solve.call(changed).empty?
