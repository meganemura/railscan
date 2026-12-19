# Replay 1522's union solver with one equation per reachable frame.
# Load only the named, reviewed fixture solver files from that experiment.
require_relative "cases"
require "sigfactory"
two = File.expand_path(ARGV.fetch(0))
%w[result_graph minimality forward_frames].each { require File.join(two, _1) }
require File.join(two, "equations")

def project(cert)
  return unless cert[:conditional_types]
  rows = {}
  cert[:active].each do |from, _, to, copy, _|
    name, args = cert[:frames][to]
    next if name == :start
    row = rows[to] ||= Inference::Equation.new([], [], [])
    if copy && cert[:frames][from].first != :start
      row.dependencies << from
    else
      row.values << args.first
    end
  end
  claims = Inference::ResultGraph.new(rows).solve.transform_values(&:values)
  proof = Inference::Minimality.ranks(rows)
  raise unless Inference::Minimality.valid?(rows, claims, proof)
  actual = {}
  claims.each { |i, set| (actual[cert[:frames][i].first] ||= Set.new).merge(set) }
  raise unless actual == cert[:conditional_types].transform_values(&:to_set)
  actual
end

I = Set["::Integer"]
S = Set["::String"]
expected = {narrow: I, union: I | S, correlated: I, reversed: S,
            unseen: I | S, cycle: I, mixed_cycle: I | S, seedless: Set.new}
Cases::CASES.each do |label, source|
  cert = Flow::Program.new(source).analyze
  actual = project(cert)
  if label == :external
    raise if actual
    next
  end
  raise label.to_s unless actual.fetch(:visit, Set.new) == expected.fetch(label)
  if [:narrow, :union].include?(label)
    inputs = %w[visit carry].map { Struct.new(:name, :open).new(_1, nil) }
    graph = RecursiveFormals.equations(source, inputs, Hash.new { |h,k| h[k] = [] })
    baseline = Inference::ResultGraph.new(graph).solve
    raise unless baseline.fetch("visit").values == I | S
    tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("chain.rb", 1, source: source))
    raise unless ForwardFrames.check(tree, actual.transform_keys(&:to_s))
    raise unless actual.fetch(:carry) == I | S
  end
  puts [label, actual.transform_values(&:to_a), cert[:absent_sites]].inspect
end
