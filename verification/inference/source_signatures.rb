# frozen_string_literal: true
require_relative "model_action_reads"

# Count signature completeness separately from body coverage. Keep every
# unindexed definition; never insert path-specific parameters here.
module SourceSignatures
  module_function
  def report(records,rows,known)
    index = rows.to_h { |key,r| [[r[:path],r[:fn].location.start_offset],key] }
    counts = Hash.new(0)
    records.map do |id,_|
      key = index[id]
      proof = known[key]
      if !proof
        counts[:unknown] += 1
        [id,key,nil]
      elsif rows[key][:fn].parameters || rows[key][:fn].breadth_first_search { |n| Prism::YieldNode === n }
        counts[:partial] += 1
        [id,key,proof[:types]]
      else
        counts[:complete] += 1
        line = "def #{'self.' if key[1] == :singleton}#{key.last}: () -> (#{proof[:types].join(' | ')})"
        RBS::Parser.parse_signature("class Example\n  #{line}\nend\n")
        [id,key,proof[:types],line]
      end
    end.then { |entries| [counts,entries] }
  end
end

if $PROGRAM_NAME == __FILE__
  stats,records,rows,models = TailComposition.inventory(*ARGV)
  base,_,mixed = TailComposition.solve(rows,models,ARGV.last)
  prior,_,final = ModelWrites.solve(rows,models,ARGV.last)
  [base,mixed,prior,final].each do |solution|
    counts,entries = SourceSignatures.report(records,rows,solution)
    raise unless counts.values.sum == stats[:total]
    warn [solution.size,counts].inspect
    entries.each { puts JSON.generate(_1) } if solution.equal?(final)
  end
end
