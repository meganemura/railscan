# frozen_string_literal: true
require_relative "source_signatures"
require_relative "shadow_independence"

module IndependentSignatures
  module_function
  def solve(rows,models,contracts)
    _,_,prior = ModelWrites.solve(rows,models,contracts)
    direct = {}
    rows.except(*prior.keys).each do |key,row|
      result = ShadowIndependence.derive(row[:fn]) or next
      direct[key] = row.except(:fn).merge(result)
    end
    # self is receiver-relative. No cross-receiver substitution here.
    absolute = direct.reject { |_,p| p[:types].include?("self") }
    stable = prior.reject { |_,p| p[:types].include?("self") }
    _,links = MemoTailDispatch.build(rows,models:,closed:rows.keys.map(&:first).uniq,boot:"source hypothesis")
    expanded = NormalTailGraph.solve(rows,links,seeds:stable.merge(absolute))
    [prior,direct,expanded.merge(prior).merge(direct)]
  end
end

if $PROGRAM_NAME == __FILE__
  stats,records,rows,models = TailComposition.inventory(*ARGV)
  prior,direct,known = IndependentSignatures.solve(rows,models,ARGV.last)
  raise unless prior.all? { |k,p| known.fetch(k) == p }
  counts,entries = SourceSignatures.report(records,rows,known)
  p [stats[:total],prior.size,direct.size,known.size,counts]
  p direct.values.map { _1[:types] }.tally
  entries.each { puts JSON.generate(_1) }
end
