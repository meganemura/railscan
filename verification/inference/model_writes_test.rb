# frozen_string_literal: true
require_relative "model_writes"
stats,_,rows,models = TailComposition.inventory(*ARGV)
before,writes,after = ModelWrites.solve(rows,models,ARGV.last)
p [stats[:total],before.size,writes.size,after.size]
p after.keys-before.keys
p writes.group_by { _1[:site].last }.transform_values(&:size)
writes.each { puts JSON.generate(_1) }
raise unless before.all? { |k,p| after.fetch(k) == p } && after.size == 190 && writes.size == 32
raise unless after.fetch(["Mod::MailsController",:instance,:set_mod_mail])[:types] == ["::ModMail","nil"]
["Domain.new([{a:1}])","Domain.new(params)","Domain.find(params[:id])"].each do |rhs|
  row = NormalTailGraph.index("x"=>"class X; def set; @record = #{rhs}; end; end").values.first
  raise if ModelWrites.infer(row,row[:fn].body.body.first,models,{})
end
