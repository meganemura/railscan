# frozen_string_literal: true
require "prism"
require_relative "array_reader"
require_relative "rest_exit_closure"
owner = "::Pipeline"
source = <<~SRC
  def emit(x) = forward(x)
  def forward(x) = finish(x)
  def finish(x) = x.persisted?
  def cycle_a(x) = cycle_b(x)
  def cycle_b(x) = cycle_a(x)
  def filter(x) = (return nil if x.nil?; finish(x))
SRC
ast = Prism.parse(source)
raise unless ast.success?
positions = []
rows = ast.value.statements.body.map do |node|
  n = node.body.body.first
  if Prism::CallNode === n
    start = {"line"=>n.location.start_line,"column"=>n.location.start_character_column}
    positions << [["pipeline.rb",start,{},n.name.to_s],"typed",["#{owner}##{n.name}"]]
  end
  {key:[owner,:instance,node.name],types:["untyped","untyped"],path:"pipeline.rb",node:node}
end
initial = rows.to_h { |m| [[owner,:forward,m[:key].last],"::Order"] }
run = lambda do |calls,seed|
  state = initial.dup
  state[[owner,:return,:finish]] = "bool" if seed
  RestExitClosure.propagate(owner,rows,calls,state,{})
  state.reject { |(_,k,_),_| k != :return }.keys.map(&:last)
end
raise unless run.call(positions,true) == [:finish,:forward,:emit]
raise unless run.call(positions,false).empty?
raise unless run.call(positions.reject { _1.first.last == "finish" },true) == [:finish]
