# frozen_string_literal: true
require_relative "population_bridge"
app = ARGV.fetch(0)
loaded = PopulationBridge.build(app,"#{app}/.sigfactory/results.json")
absent = PopulationBridge.build(app,nil)
raise if absent[:results_sha] || absent[:rows].any? { _1[:decisions] || _1[:decision_state] != :missing_file }
sides = ->(dataset) { dataset[:rows].flat_map { _1[:source]+_1[:facts] } }
raise unless sides.call(loaded) == sides.call(absent)
raise unless loaded[:perform][:source_defs] == 6 && loaded[:perform][:facts_methods] == 6 && loaded[:perform][:source_slots] == 15
raise unless loaded[:perform][:disposition] == {aligned:6}
row = loaded[:rows].find { _1[:key].first == "::BatchJob" && _1[:key].last == "perform" }
a,b = [row[:source].first,row[:facts].first]
trial = ->(src,facts) { PopulationBridge.reconcile(src,facts,nil).fetch(0).fetch(:status) }
raise unless trial.call([a,a.merge(def_byte:77)],[b]) == :collision && trial.call([a],[b,b]) == :collision
raise unless trial.call([a.merge(uncertain:"singleton class")],[b]) == :receiver
raise unless trial.call([a],[b.merge(params:b[:params].reverse)]) == :parameter_mismatch
raise unless trial.call([a],[]) == :source_only && trial.call([],[b]) == :facts_only
p absent[:summary]
