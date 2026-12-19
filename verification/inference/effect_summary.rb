# frozen_string_literal: true

require_relative "heap_evidence"

# Edges in this finite IR require a proof of all dispatch targets and of
# the actual-to-formal mapping. nil means an unresolved edge. The entries
# describe *may write*, not whether a method terminates or returns.
class Effects
  Entry = Data.define(:arity, :writes, :edges)
  Edge = Data.define(:targets, :actuals)

  def initialize(entries)
    @effects = entries.transform_values do |entry|
      raise ArgumentError unless entry.writes.all? { (0...entry.arity).cover?(_1) }
      entry.writes.to_set
    end
    incoming = Hash.new { |h, k| h[k] = [] }
    entries.each do |name, entry|
      entry.edges.each do |edge|
        mapping = edge.actuals
        targets = edge.targets
        if !targets || targets.empty? || targets.any? { entries[_1]&.arity != mapping.size } ||
           mapping.any? { !(0...entry.arity).cover?(_1) }
          @effects.fetch(name).merge(0...entry.arity)
        else
          targets.each { incoming[_1] << [name, mapping] }
        end
      end
    end
    queue = @effects.flat_map { |name, slots| slots.map { [name, _1] } }
    queue.each do |callee, index|
      incoming.fetch(callee, []).each do |caller, mapping|
        slot = mapping.fetch(index)
        queue << [caller, slot] if @effects.fetch(caller).add?(slot)
      end
    end
    @arity = entries.transform_values(&:arity)
  end

  def apply(heap, name, actuals)
    return :unsupported unless @arity[name] == actuals.size
    @effects.fetch(name).each { heap.step(:escape, actuals.fetch(_1)) }
    :checked
  end
end

if $PROGRAM_NAME == __FILE__
  edge = Effects::Edge
  entry = Effects::Entry
  # relay(a,b) -> cycle(b,a) -> relay(a,b), or sink(b,a)
  graph = {
    relay: entry.new(2, [], [edge.new([:cycle], [1, 0])]),
    cycle: entry.new(2, [], [edge.new([:relay], [1, 0]), edge.new([:sink], [0, 1])]),
    sink: entry.new(2, [0], [])
  }
  versions = [
    [graph, [true, false]],
    [graph.merge(sink: entry.new(2, [1], [])), [false, true]],
    [graph.merge(sink: entry.new(2, [], [edge.new(nil, [0])])), [false, false]],
    [graph.reject { |key, _| key == :sink }, [false, false]],
    [graph.merge(sink: entry.new(1, [], [])), [false, false]],
    [graph.merge(sink: entry.new(2, [], [])), [true, true]],
    [graph, [true, false]]
  ]
  # Observe the cycle at several depths. The sink is redefined between
  # snapshots, never assumed stable across checks.
  fixture = Class.new do
    def relay(a, b, depth) = cycle(b, a, depth)
    def cycle(a, b, depth) = depth.zero? ? sink(a, b) : relay(b, a, depth - 1)
  end
  versions.each do |definitions, expected|
    effects = Effects.new(definitions)
    [true, false].each do |shared|
      heap = AliasEvidence.new
      names = %i[a b]
      names.each { heap.step(:fresh, _1) }
      heap.step(:copy, :b, :a) if shared
      raise unless effects.apply(heap, :relay, names) == :checked
      raise unless effects.apply(heap, :other, names) == :unsupported
      result = names.map { heap.known?(_1) }
      if (sink = definitions[:sink]) && sink.arity == 2 && sink.edges.empty?
        fixture.define_method(:sink) { |a, b| sink.writes.each { [a, b].fetch(_1) << :outside } }
        [0, 1, 5].each do |depth|
          a = [1]
          b = shared ? a : [1]
          fixture.new.relay(a, b, depth)
          raise unless result == [a, b].map { _1.last.is_a?(Integer) }
        end
      end
      raise result.inspect unless result == (shared ? [expected.all?] * 2 : expected)
    end
  end
  puts "#{versions.size} graphs, each with separate and shared arguments"
end
