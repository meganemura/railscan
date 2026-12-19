# frozen_string_literal: true
require_relative "model_action_reads"
_,_,rows,models = TailComposition.inventory(*ARGV)
_,writes,_ = ModelWrites.solve(rows,models,ARGV.last)
reads = ModelActionReads.solve(rows,writes)
raise unless reads.size == 15
reads = ModelActionReads.solve(rows,writes,prefix:true)
p reads.size
p reads.group_by { [_1[:write][:key].first,_1[:action],_1[:types]] }.transform_values(&:size)
reads.each { puts JSON.generate(_1) }
raise unless reads.size == 22 && reads.count { _1[:types].include?("nil") } == 4
raise unless reads.map { [_1[:write][:path],_1[:read]] }.uniq.size == reads.size
raise unless ModelActionReads.solve(rows,writes.reject { _1[:field] == :@reparent_user },prefix:true).size == 15
raise unless ModelActionReads.solve(rows,[],prefix:true).empty?
