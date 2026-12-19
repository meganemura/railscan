require_relative "roots"
require "json"

count = Hash.new(0)
ARGF.each_line do |line|
  row = JSON.parse(line,symbolize_names:true)
  next if row[:hold]
  a = row[:initial][:a].first
  b = row[:initial][:b].first
  later = row[:final][:b].first
  mode = row.fetch(:mode).to_sym
  graph = {
    registry: [:edges,mode], quiet: [:edges],
    method_a: [:append,a], method_b: [:append,b],
    proc_b: [:edges,:cell], cell: [:append,later],
    nested_b: [:edges,:box], refreshed_b: [:edges,:box],
    box: [:edges,:slot], slot: [:append, mode == :refreshed_b ? later : b]
  }
  epoch = row[:id]
  proof = Roots.resolve(graph, epoch:)
  raise if proof.valid?(graph,epoch: epoch + 1)
  raise unless proof.destinations.include?(row[:read]) == row[:hit]
  # Check cache of destination sets only. Read identity and base eligibility
  # are separate dependencies and are always checked anew.
  graph.each_key do |key|
    changed = graph.merge(key => [:opaque])
    fresh = Roots.resolve(changed,epoch:)
    raise unless proof.valid?(changed,epoch:) == !fresh.nil?
    count[fresh ? :reused : :revoked] += 1
  end
  # The receiver of a bound Method stays fixed across later rebinding.
  # A copied box slot stays fixed until the slot itself is written.
  if b != later
    switched = graph.merge(cell: [:append,b])
    raise unless proof.valid?(switched,epoch:) == (mode != :proc_b)
    count[:cell_flip] += 1 if mode == :proc_b && row[:read] == later
    slot = graph.merge(slot: [:append,mode == :refreshed_b ? b : later])
    raise unless proof.valid?(slot,epoch:) == ![:nested_b,:refreshed_b].include?(mode)
    count[:slot_flip] += 1 unless proof.valid?(slot,epoch:)
  end
  # Same source and prior loop. Change only the external registration.
  changed = graph.merge(registry: [:edges,:method_b,:proc_b])
  raise if proof.valid?(changed,epoch:)
  combined = Roots.resolve(changed,epoch:)
  raise unless combined.destinations == [b,later].uniq.sort
  changed[:cell] = [:opaque]
  raise if Roots.resolve(changed,epoch:)
  count[:both] += 1
  puts JSON.generate(id:row[:id],mode:,deps:proof.dependencies,targets:proof.destinations,ranks:proof.ranks)
end
raise unless count[:both] == 552 * 6
warn count.inspect

# Mutating a nested row in place must not mutate the proof. A cyclic
# inventory is a finite graph of possible targets, not an execution trace.
graph = {registry: [:edges,:box],box: [:edges,:registry,:writer],writer: [:append,2]}
proof = Roots.resolve(graph,epoch: 0)
raise unless proof.destinations == [2]
graph[:writer][1] = 3
raise if proof.valid?(graph,epoch: 0)
graph.delete(:writer)
raise if Roots.resolve(graph,epoch: 0)
