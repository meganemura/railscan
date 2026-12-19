# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
report = JSON.parse(File.read(file))
sites = report.fetch("positions")
state = {["::TypedId::Type",:ivar,:@id_class]=>"(singleton(::TypedId))?"}
spaces = flow.facts["namespaces"].group_by { _1["name"] }
solve = lambda do |fields=state,positions=sites|
  SingletonProjection.solve(root,flow.rows,positions,fields,spaces).first
end
raise unless solve.call == {["::TypedId::Type",:return,:deserialize]=>"::TypedId?"}
raise unless solve.call({}).empty?
raise unless solve.call(state,sites.reject { _1.first.last == "attr_reader" }).empty?
spaces["Special"] = [{"name"=>"Special","superclass"=>"Customer::Id","defined_methods"=>[{"name"=>"[]","singleton"=>true}]}]
raise unless solve.call.empty?
