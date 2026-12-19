# frozen_string_literal: true
require_relative "delivery_state"
flow = DeliveryState.new(ARGV.first,controllers:true)
report = JSON.parse(File.read(ARGV.last))
proof = report["evidence"].find { _1["group"] == "singleton_constructor" }
origin = proof.fetch("origins").first
owner = origin.fetch("owner")
site = Struct.new(:receiver,:receiver_type,:path,:line,:name,:kind,:reached,:spread,keyword_init:true)
call = site.new(**origin["calls"].first.slice(*site.members.map(&:to_s)).transform_keys(&:to_sym))
spaces = flow.facts["namespaces"].group_by { _1["name"] }
solve = lambda do |calls,hosts=[]|
  SingletonConstructor.solve(flow.rows,calls,hosts,spaces,Hash.new([])).first
end
arg = [owner,:constructor,0]
ivar = [owner,:ivar,:@id_class]
raise unless solve.call([call]) == {arg=>"singleton(::TypedId)",ivar=>"(singleton(::TypedId))?"}
raise unless solve.call([call],["TypedId::Type"]).empty?
other = call.dup
other.line = 999
raise unless solve.call([call,other]).empty?
other.receiver_type = "untyped"
raise unless solve.call([call,other]).empty?
spaces["TypedId::Type"].first["defined_methods"] << {"name"=>"id_class="}
raise unless solve.call([call]).keys == [arg]
