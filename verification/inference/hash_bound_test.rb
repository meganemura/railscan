# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
storage = DeliveryPositions.declarations(flow.base)
data = JSON.parse(File.read(file))
sites = data.fetch("positions")
solve = ->(calls,decl=storage) { HashBound.solve(flow.rows,decl,calls,{}) }
claims,proof = solve.call(sites)
raise claims.inspect unless claims.keys.map(&:last).sort == %i[fill hydrate mark]
entry = claims.fetch(["::CacheHydrator",:hash_bound,:hydrate])
raise unless entry.drop(1) == [true,[["id","::Integer"]],[["current_reply","bool"],["note","::String?"]]]
raise unless solve.call(sites.reject { _1.first.last == "[]" }).first.keys.map(&:last) == [:mark]
raise unless solve.call(sites.reject { _1.first.last == "key?" }).first.keys.map(&:last) == [:fill]
raise unless solve.call(sites+sites).first.empty?
stale = storage.dup
stale[["::CacheHydrator",:instance,:@notes]] = ["::Hash[::Integer, untyped]"]
raise unless solve.call(sites,stale).first.keys.map(&:last) == [:mark]
if ENV["HASH_BOUND"] == "after"
  saved = data.fetch("evidence").find { _1["group"] == "hash_bound" }
  raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([claims.to_a,proof]))
  index = Inventory.index(File.join(File.dirname(file),"sig"))
  claims.each do |(owner,_,id),(interface,nullable,*)|
    method = index.fetch([owner,:instance,id]).first.last.overloads.first.method_type
    type = method.type.return_type
    raise unless type == method.type.required_positionals.first.type
    raise unless type.to_s == (nullable ? "(Input & #{interface})?" : "Input")
  end
end
require File.expand_path("app/services/cache_hydrator",root)
record = Struct.new(:id,:note,:current_reply,:flagged)
cache = CacheHydrator.new
cache.instance_variable_set(:@user,Object.new)
raise unless cache.hydrate(nil).nil?
[1,3,99].each do |id|
  item = record.new(id)
  raise unless cache.hydrate(item).equal?(item)
  raise unless item.note == (id == 1 ? "first" : nil) && item.current_reply == (id != 99)
end
