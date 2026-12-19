# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
data = JSON.parse(File.read(file))
sites = data["evidence"].find { _1["owner"] == "::FilterQuery" && _1["shapes"] && _1["sites"] }.fetch("sites")
calls = sites.map { |s| Struct.new(*s.keys.map(&:to_sym)).new(*s.values) }
owner = "::FilterQuery"
read = [owner,:return,:count]
group = [owner,:return,:grouped]
run = ->(p) { flow.parameter_union(p,calls).first }
positions = data["positions"]
base = run.call(positions)
raise unless base[read] == "(::Integer)?" && base[group] == "::Integer" && !base.key?([owner,:ivar,:@results_count])
raise if run.call(positions.reject { _1.first.last == "group" })[read]
row = flow.rows.find { _1[:key] == [owner,:instance,:grouped] }
original = row[:node]
source = File.read(File.join(root,row[:path]))
[["is_a? Hash","is_a? Array"],["if @results_count","unless @results_count"],["dup.count","dup.count(:total)"],[":status",":unknown"]].each do |a,b|
  ast = Prism.parse(source.sub(a,b))
  raise unless ast.success?
  row[:node] = ast.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :grouped }
  changed = run.call(positions)
  raise b if changed[read] || changed[group]
end
row[:node] = original
raise unless run.call(positions) == base
ENV["PARAM_CLOSED"] = "0"
open_state = run.call(positions)
raise unless open_state[group] == "::Integer" && !open_state.key?(read)
