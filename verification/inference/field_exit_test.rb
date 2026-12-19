# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
spaces = flow.facts["namespaces"].group_by { _1["name"] }
trace = JSON.parse(File.read(file),symbolize_names:true)
target = ["::NotifyJob",:return,:floor]
raise unless trace[:state].any? { |key,t| key == ["::NotifyJob","return","floor"] && t == "(::Integer)?" }
field = ["::NotifyJob",:ivar,:@floor]
solve = lambda do |rows,type|
  state = {field=>type}
  FieldExit.solve(rows,spaces,state,[])
  state[target]
end
raise if solve.call(flow.rows,nil)
raise unless solve.call(flow.rows,"(::Money)?") == "(::Money)?"
["@floor = other","@floor ||= 0","instance_variable_set(:@floor, 1)"].each do |statement|
  node = Prism.parse("def overwrite; #{statement}; end").value.statements.body.first
  raise if solve.call(flow.rows + [{node:,key:["::NotifyJob",:instance,:overwrite]}],"(::Integer)?")
end
