# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
storage = DeliveryPositions.declarations(flow.base)
data = JSON.parse(File.read(file))
sites = data.fetch("positions")
solve = ->(index) { HashBound.solve(flow.rows,index,sites,{}) }
claims,proof = solve.call(storage)
keys = claims.keys.select { _1.first == "::SummaryHydrator" }
raise unless keys.map(&:last).sort == %i[apply_summary apply_vote hydrate]
hydrate = ["::SummaryHydrator",:hash_bound,:hydrate]
setters = claims.fetch(hydrate).last.to_h
raise unless setters["vote_summary"] == "::Array[::String]?"
raise unless setters["current_vote"] == "::Hash[::Symbol, ::Integer | ::String]?"
raise unless setters["current_reply"] == "bool"
slot = ["::SummaryHydrator",:instance,:@votes]
changed = storage.dup
record = "{ vote: ::Integer, reason: ::String? }"
changed[slot] = ["::Hash[::Integer, #{record}]"]
raise unless solve.call(changed).first.fetch(hydrate).last.to_h.fetch("current_vote") == "#{record}?"
["::Array[untyped]","::Hash[::Symbol, untyped]","{ vote: ::Integer, reason: untyped }","::String | untyped","top"].each do |bad|
  changed[slot] = ["::Hash[::Integer, #{bad}]"]
  remaining = solve.call(changed).first
  raise unless (remaining.keys & keys).map(&:last) == [:apply_summary]
end
if ENV["COMPOUND_BOUND"] == "after"
  saved = data.fetch("evidence").find { _1["group"] == "hash_bound" }
  raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([claims.to_a,proof]))
end
require File.expand_path("app/services/summary_hydrator",root)
comment = Struct.new(:id,:current_vote,:vote_summary,:current_reply)
flow = SummaryHydrator.new
flow.instance_variable_set(:@user,Object.new)
hit = flow.hydrate(comment.new(2))
raise unless hit.current_vote == {vote:2,reason:"up"} && hit.vote_summary == ["two"] && hit.current_reply
miss = flow.hydrate(comment.new(3))
raise unless miss.current_vote.nil? && miss.vote_summary.nil? && miss.current_reply == false
