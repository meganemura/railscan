# frozen_string_literal: true
require_relative "yielded_contract"
schema = SchemaPairs.schema(File.read(ARGV.pop))
stats,records,rows,models = TailComposition.inventory(*ARGV)
_,_,prior = IndependentSignatures.solve(rows,models,ARGV.last)
bindings = models.to_h { |m| [m,m.gsub(/([a-z])([A-Z])/,'\1_\2').downcase.sub(/y$/,"ie")+"s"] }
_,_,pairs = SchemaPairs.solve(rows,bindings,schema)
api = {write:YieldedContract.cache_contract}
facts = YieldedContract.solve(rows,api)
p facts.keys
raise unless YieldedContract.solve(rows,{}).empty?
known = prior.merge(pairs).merge(facts)
raise unless prior.all? { |k,p| known.fetch(k) == p }
counts,entries = SourceSignatures.report(records,rows,known)
p [stats[:total],prior.size,known.size,counts]
entries.each { puts JSON.generate(_1) }
raise unless known.size == 207 && facts.size == 6 && facts.values.all? { _1[:types] == ["bool?"] }
["break 1","return 1","items.each { return 1 }"].each do |body|
  src = "class K; def self.store; yield; Rails.cache.write('k',1); end; def self.view; store { #{body} }; end; end"
  raise unless YieldedContract.solve(NormalTailGraph.index("k"=>src),api).keys == [["K",:singleton,:store]]
end
