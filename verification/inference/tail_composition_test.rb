# frozen_string_literal: true
require_relative "tail_composition"
root,contracts = ARGV
stats,records,rows,models = TailComposition.inventory(root,contracts)
base,api,full = TailComposition.solve(rows,models,contracts)
raise unless records.size == stats[:total] && records.count { _1.last } == full.size
raise unless full.values.all? { _1[:verified] == false }
p stats
p full.keys - base.keys - api.keys
selectors = ControllerOrigins.contracts(contracts).keys + PersistenceOrigins.contracts(contracts).keys
selectors.each do |selector|
  _,_,reduced = TailComposition.solve(rows,models,contracts,omit:[selector])
  removed = full.keys-reduced.keys
  raise unless reduced.all? { |k,r| full.fetch(k)[:types] == r[:types] }
  p [selector,removed.size] unless removed.empty?
end
_,_,none = TailComposition.solve(rows,models,contracts,omit:selectors)
raise unless none == base
