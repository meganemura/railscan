# frozen_string_literal: true
require_relative "role_contracts"
stats,records,rows,_,known = ConditionalReport.solve(*ARGV)
_,_,_,models = TailComposition.inventory(*ARGV.take(2))
api = RoleContracts.index(ARGV[1])
facts = RoleContracts.solve(rows,models,api)
p facts.keys
p facts.values.map { _1[:types] }.tally
ConditionalReport.add!(known,facts)
counts,entries = SourceSignatures.report(records,rows,known)
p [stats[:total],known.size,counts]
raise unless known.size == 252 && counts == {complete:209,unknown:517,partial:43}
api.each_key do |key|
  left = RoleContracts.solve(rows,models,api.except(key))
  raise unless left.all? { |k,p| facts.fetch(k) == p }
  p [key,facts.size-left.size]
end
entries.each { |entry| puts JSON.generate([*entry,known[entry[1]]]) }
