# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
require File.join(File.realpath(root),"app/services/query_options")
flow = DeliveryState.new(root)
positions = JSON.parse(File.read(file)).fetch("positions")
owner = "::QueryOptions"
ctor = flow.rows.find { _1[:key] == [owner,:instance,:initialize] }
original = ctor[:node]
saved = File.read(File.join(root,ctor[:path]))
run = -> { flow.option_domains(positions,[]).first }
state = run.call
raise unless state[[owner,:ivar,:@page]] == "(::Integer)?" && state[[owner,:return,:offset]] == "::Integer"
raise if state[[owner,:reader,:page]]
['@page = input[:raw]','@page ||= 1','@page = nil','@page += 1'].each do |replacement|
  ast = Prism.parse(saved.sub('@page = 1',replacement))
  raise unless ast.success?
  ctor[:node] = ast.value.breadth_first_search { Prism::DefNode === _1 && _1.name == :initialize }
  held = run.call
  raise unless (state.keys-held.keys).size == 4 && !held[[owner,:ivar,:@page]]
end
ctor[:node] = original
raise unless run.call == state
[{}, {page:"0"}, {page:"8"}, {page:-4}].each do |input|
  query = QueryOptions.new(input)
  raise unless query.number.is_a?(Integer) && query.offset == (query.number-1)*20 && query.following == query.number+1
end
raise unless QueryOptions.allocate.number.nil?
begin
  QueryOptions.allocate.offset
  raise "expected nil receiver"
rescue NoMethodError => e
  raise unless e.receiver.nil? && e.name == :-
end
nonstandard = Object.new
def nonstandard.to_i = "nonstandard"
raise unless QueryOptions.new(page:nonstandard).number == "nonstandard"
