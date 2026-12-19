# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
data = JSON.parse(File.read(file))
sites = data["evidence"].find { _1["sites"] }.fetch("sites")
calls = sites.map { |s| Struct.new(*s.keys.map(&:to_sym)).new(*s.values) }
run = ->(cs) { flow.parameter_union(data["positions"],cs).first }
expected = run.call(calls)
raise unless expected.size == 4
raise unless run.call(calls.take(1)).size == 1
more = calls.first.dup
more.receiver_type = "untyped"
raise unless run.call(calls+[more]).size == 1
def changed(row,pattern,replacement)
  original = row[:node]
  ast = Prism.parse(original.slice.sub(pattern,replacement))
  raise unless ast.success?
  row[:node] = ast.value.statements.body.first
  yield
ensure
  row[:node] = original
end
ctor = flow.rows.find { _1[:key] == ["::FilterQuery",:instance,:initialize] }
["input = other", "input[:results_count] = nil","@results_count = nil"].each do |code|
  changed(ctor,"@page = 1","#{code}; @page = 1") { raise unless run.call(calls).size == 2 }
end
helper = flow.rows.find { _1[:key] == ["::FilterController",:instance,:search_params] }
# Keep the original file offsets for the typed dispatch guard.
path = File.join(root,helper[:path])
original = helper[:node]
ast = Prism.parse(File.read(path).sub(":q, :what",":q, :results_count, :what"))
helper[:node] = ast.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :search_params }
raise unless run.call(calls).size == 2
helper[:node] = original
raise unless run.call(calls) == expected
