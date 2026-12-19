# frozen_string_literal: true
require_relative "spawn_paths"
templates = File.readlines(ARGV.pop).grep(/^\{/).to_h do |line|
  p = JSON.parse(line,symbolize_names:true)
  [p[:method].to_sym,p]
end
stats,records,rows,models = TailComposition.inventory(*ARGV)
base,b0 = SpawnPaths.catalog(rows,models,{})
paths,b1 = SpawnPaths.catalog(rows,models,templates)
p [base.size,paths.size,b0.size,b1.size]
p b1.keys-b0.keys
p paths.except(*base.keys).values.map { _1[:steps].last[:site].last }.tally
require_relative "spawn_fixed_point"
ENV["COUNT_BRANCHES"] = "1"
scopes = CountScopeGraph.index(ARGV.first)
known,rounds = SpawnFixedPoint.solve(rows,models,templates,scopes)
p rounds
p known.transform_values { _1[:types] }
raise unless rounds.map(&:size) == [3,1,2]
raise unless known.fetch(["Story",:instance,:most_recent_similar])[:types] == ["::Story?"]
%i[order joins preload none].each do |name|
  reduced,_ = SpawnFixedPoint.solve(rows,models,templates.except(name),scopes)
  raise unless reduced.all? { |k,p| known[k] == p }
  p [name,known.size-reduced.size]
end
without,_ = SpawnFixedPoint.solve(rows,models,templates,{})
raise unless without.size == 3
_,_,prior = IndependentSignatures.solve(rows,models,ARGV.last)
prior.merge!(YieldedContract.solve(rows,{write:YieldedContract.cache_contract}))
schema = SchemaPairs.schema(File.read(ENV.fetch("SCHEMA")))
bindings = models.to_h { |m| [m,m.gsub(/([a-z])([A-Z])/,'\1_\2').downcase.sub(/y$/,"ie")+"s"] }
prior.merge!(SchemaPairs.solve(rows,bindings,schema).last)
raise unless (prior.keys & known.keys).empty?
counts,entries = SourceSignatures.report(records,rows,prior.merge(known))
p [stats[:total],prior.size,prior.size+known.size,counts]
entries.each { puts JSON.generate(_1) }
known.each_value { puts JSON.generate(_1) }
