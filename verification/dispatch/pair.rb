# Replay against 1522's graph. Only a synthetic closed world is supplied.
require_relative "closure"
require File.expand_path(ARGV.fetch(0))

D = Inference::DispatchGraph
term = D::Site.new(4, "x", true)
root = ["Base#wrap", "w"]
site = [*root, term]
ids = [["Left#x", "l"], ["Right#x", "r"], ["Other#x", "o"]]
solver = D.new([D::Body.new(*root, [term])] + ids.map { D::Body.new(*_1, ["true"]) })
def replay(solver, root, site, ids, second, supplied)
  graph = {a: {send: true, chain: [0], next: []},
           b: {send: true, chain: [second], next: []}}
  domain = Closure.domain([:a, :b], graph)
  closed = domain.is_a?(Array) && domain.all? { ids.fetch(_1, nil) } &&
           ids.values_at(*domain).uniq.size == domain.size
  evidence = D::Evidence.new(ids.values_at(*supplied), closed, closed)
  required = closed ? {site => ids.values_at(*domain)} : {}
  solver.solve({site => evidence}, required: required).fetch(root).result
end

[[1, [0, 1], "true"], [1, [0], nil], [2, [0, 1], nil],
 [:unknown, [0, 1], nil], [1, [0, 2], nil]].each do |second, supplied, expected|
  actual = replay(solver, root, site, ids, second, supplied)
  raise [second, supplied, actual].inspect unless actual == expected
end
# A lossy key projection must fail before deduplication.
raise if replay(solver, root, site, [ids.first, ids.first], 1, [0])
puts "pair ok"
