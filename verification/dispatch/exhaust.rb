# Compare the worklist to direct enumeration. Two states suffice for a
# back-edge, simultaneous roots, a stale identity and a missing witness.
require_relative "closure"

chains = [nil, [:unknown, 0], [:absent, 0, :unknown], [1]]
sets = [[], [0], [1], [0, 1]]
counts = Hash.new(0)
chains.product(chains, sets, sets, sets.drop(1), sets).each do |a, b, x, y, roots, ids|
  graph = [a, b].zip([x, y]).map { |chain, edges| {send: !chain.nil?, chain: chain, next: edges} }
  result = Closure.check(roots, graph, ids)
  # Every reachable vertex is at distance zero or one.
  reach = roots | roots.flat_map { |i| [x, y][i] }
  outcomes = reach.filter_map { |i| [a, b][i] }.map { |c| c == chains[2] ? 0 : c.first }.uniq
  expected = !outcomes.empty? && !outcomes.include?(:unknown) && outcomes.sort == ids
  raise [graph, roots, ids, result].inspect unless expected == result.is_a?(Array)
  raise unless !expected || result == ids
  counts[expected ? :supported : result] += 1
end
p counts
