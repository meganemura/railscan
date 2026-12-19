# frozen_string_literal: true
require_relative "rescued_body"
templates = File.readlines(ARGV.pop).grep(/^\{/).to_h do |line|
  p = JSON.parse(line,symbolize_names:true)
  [p[:method].to_sym,p]
end
_,_,rows,models = TailComposition.inventory(*ARGV)
known,_ = SpawnFixedPoint.solve(rows,models,templates,{})
handlers = rows.values.filter_map { RescuedBody.derive(_1) }
writes = rows.values.filter_map { RescuedBody.assignment(_1,known) }
p handlers.map { [_1[:key],_1[:types]] }
p writes.map { [_1[:key],_1[:types],_1[:skipped]] }
raise unless handlers.size == 1 && writes.size == 1
hit = RescuedBody.guarded_reads(writes.first,handlers.first,rows,prior: :absent)
raise unless hit.one? && hit.first[:receiver] == "::Topic"
raise unless RescuedBody.guarded_reads(writes.first,handlers.first,rows,prior: :unknown).empty?
raise if RescuedBody.assignment(rows.fetch(writes.first[:key]),{})
puts JSON.generate(hit)
