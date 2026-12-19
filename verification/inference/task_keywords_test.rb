# frozen_string_literal: true
require_relative "delivery_state"
flow = DeliveryState.new(ARGV.fetch(0))
state,evidence = flow.solve([],[],"state")
owner = "::NotifyJob"
raise unless state[["::ArchiveJob",:arg,1]] == "bool"
raise unless state[[owner,:arg,0]] == "::Coupon" && state[[owner,:arg,1]] == "::Integer"
raise if state.key?([owner,:arg,2])
record = evidence.find { _1[:owner] == owner && _1[:tasks] }
task = record[:tasks].fetch(0)
params = flow.jobs[owner][:row][:node].parameters.compact_child_nodes
def combine(params,tasks)
  TaskDeliveries.merge(params,tasks,Array.new(params.size),[])
end
unknown = task.merge(keywords:task[:keywords].merge("minimum"=>nil))
raise unless combine(params,[task,unknown]) == ["::Coupon",nil,nil]
missing = task.merge(keywords:task[:keywords].except("minimum"))
raise unless combine(params,[task,missing]).all?(&:nil?)
extra = task.merge(keywords:task[:keywords].merge("surprise"=>"true"))
raise unless combine(params,[task,extra]).all?(&:nil?)
raise if TaskDeliveries.keywords(Prism.parse("f(x, **attrs)").value.statements.body.first.arguments.arguments)
