# frozen_string_literal: true
require_relative "action_results"
stats,_,rows,models = TailComposition.inventory(*ARGV)
before,seeds,after = ActionResults.extend_results(rows,models,ARGV.last)
p [stats[:total],before.size,seeds.size,after.size]
p seeds.group_by { |_,p| p[:write] ? :assignment : :format }.transform_values(&:size)
p after.keys-before.keys-seeds.keys
raise unless before.all? { |key,p| after.fetch(key) == p }
after.except(*before.keys).each { |k,v| puts JSON.generate([k,v]) }
raise unless after.size == 180 && seeds.size == 30
[true,false].each do |toggle|
  _,_,reduced = ActionResults.extend_results(rows,models,ARGV.last,formats:toggle,writes:!toggle)
  raise unless reduced.size == 165
end
api = ControllerOrigins.contracts(ARGV.last)
["f.html","f.html { render stream: true }","f.html { return 2 }"].each do |arm|
  src = "class X; def show; respond_to { |f| #{arm}; f.json { render json: {} } }; end; end"
  row = NormalTailGraph.index("x"=>src).values.first
  raise if ActionResults.format(row,api[:render])
end
