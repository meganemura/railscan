# frozen_string_literal: true
require_relative "context_cache"

dir = ARGV.fetch(0)
reports = 8.times.map { JSON.parse(File.read("#{dir}/#{_1}/graph.json")) }
graphs = reports.map { _1.fetch("nodes") }
base = graphs.first
raise unless graphs.all? { |g| g.keys.sort == base.keys.sort && base.all? { |id,n| g.fetch(id)["deps"] == n["deps"] } }
cache = ContextCache.new(base)
keys = [["adapter","Order","total"],["adapter","Order","customer_id"],["record","::WideValue"]]
raise unless cache.contracts.sort == keys.sort
states = 8.times.map { |i| keys.select.with_index { |_,j| i[j] == 1 } }
values = graphs.map { _1.transform_values { |n| n.fetch("answer") } }
matrix = 8.times.to_a.product(8.times.to_a).map do |from,to|
  cache.set_disabled(states[from])
  raise unless cache.values == values[from]
  cache.set_disabled(states[to])
  raise unless cache.values == values[to]
  changed = base.keys.select { values[from][_1] != values[to][_1] }
  raise unless (changed-cache.visits).empty?
  raise if from == to && cache.visits.any?
  {from:,to:,changed:changed.size,visits:cache.visits.size}
end
n = 100
transition = matrix.reject { _1[:from] == _1[:to] }
# Euler tour so every nontrivial directed transition occurs once per round.
edges = transition.group_by { _1[:from] }
stack = [0]
tour = []
until stack.empty?
  edge = edges.fetch(stack.last).pop
  edge ? stack.push(edge[:to]) : tour.unshift(stack.pop)
end
raise unless tour.each_cons(2).sort == transition.map { _1.values_at(:from,:to) }.sort
sequence = tour.drop(1)
# Identical cache graph and switch sequence. Exclude parsing, Rails boot,
# checker and RBS emission from both sides of the solver comparison.
times = %i[delta full].to_h do |variant|
  c = ContextCache.new(base)
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  n.times do
    sequence.each { |to| c.set_disabled(states[to],full:variant == :full) }
  end
  raise unless c.values == values[0]
  [variant,Process.clock_gettime(Process::CLOCK_MONOTONIC)-started]
end
p [matrix.size,transition.sum { _1[:visits] },transition.length*base.size,times]
File.write("#{dir}/matrix.json",JSON.pretty_generate({verified:false,keys:,matrix:,times:,n:}))
