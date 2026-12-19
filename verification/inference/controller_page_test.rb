# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root)
positions = JSON.parse(File.read(file)).fetch("positions")
owner = "::PagingController"
row = flow.rows.find { _1[:key] == [owner,:instance,:reload_page] }
original = row[:node]
source = File.read(File.join(root,row[:path]))
run = ->(p) { flow.controller_fields(p).first }
state = run.call(positions)
raise unless state.size == 4 && state[[owner,:return,:cached]] == "(::Integer)?"
raise unless run.call([])[[owner,:return,:after_reset]] == "(::Integer)?"
['@page ||= 1','@page = params[:x]', '@page = nil','instance_variable_set(:@page, false)'].each do |stmt|
  ast = Prism.parse(original.slice.sub('@page = 1',stmt))
  raise unless ast.success?
  row[:node] = ast.value.statements.body.first
  raise unless run.call(positions).empty?
end
row[:node] = original
raise unless run.call(positions) == state
