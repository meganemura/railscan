# frozen_string_literal: true

require "tmpdir"
# Run from the tree under test with bundle exec ruby -Ilib.
require File.expand_path("verification/targets/combined_parameters")
outside = Object.new
def outside.size = :outside
raise unless outside.size.is_a?(Symbol)
Dir.mktmpdir do |root|
  FileUtils.mkdir_p(%w[lib sig/own_results].map { File.join(root, _1) })
  File.write("#{root}/Steepfile", "target :app do\n disable_collection\n check 'lib'\n signature 'sig'\nend\n")
  own = "#{root}/sig/own_results/results.rbs"
  initial = <<~RBS
    class ::Cart
      def order: (bool, untyped) -> untyped
      private def pack: (untyped item) -> ::String
      private def display_item: (untyped item) -> untyped
    end
  RBS
  methods = %w[pack display_item].map do |name|
    Sigfactory::Parameters::Method.new(owner: "::Cart", name:, callers: ["::Cart"], open: nil,
      parameters: [Sigfactory::Facts::Parameter.new(kind: "req", name: "item")])
  end
  project = -> { Sigfactory::Project.open(root) }
  write_source = lambda do |value|
    File.write("#{root}/lib/cart.rb", <<~SRC)
      class Cart
        def order(flag, other)
          pack(#{value})
        end
        private
        def pack(item)
          display_item(item)
          "tea"
        end
        def display_item(item) = item.to_s
      end
    SRC
  end
  rows = ["other", "'tea'.size", "(flag ? 'tea' : other).size", "(flag ? other : 'tea').size", "other"].map do |value|
    File.write(own, initial)
    write_source.call(value)
    result = CombinedParameters.settle(root, methods, project.call, keep: -> {}, &project)
    types = File.read(own).scan(/private def \w+: \((\S+) item\)/).flatten
    raise unless types.size == 2
    puts [value, result[:rounds], types].inspect
    types
  end
  expected = %w[untyped ::Integer untyped untyped untyped]
  raise rows.inspect unless rows == expected.map { [_1, _1] }

  # Simulate a changed source between checks. A withdrawn staging
  # directory is not a baseline for the next inference run.
  [1, 2].each do |when_changed|
    File.write(own, initial)
    write_source.call("'tea'.size")
    round = 0
    result = CombinedParameters.settle(root, methods, project.call) do
      round += 1
      write_source.call("(flag ? 'tea' : other).size") if round == when_changed
      project.call
    end
    raise result.inspect unless result[:status] == "withdrawn"
    dirty = File.read(own).scan(/::Integer item/).size
    retry_result = CombinedParameters.settle(root, methods, project.call, &project)
    retained = File.read(own).scan(/::Integer item/).size
    # Discard the candidate and recompute from the unmodified signature.
    File.write(own, initial)
    clean = CombinedParameters.settle(root, methods, project.call, &project)
    raise unless clean[:status] == "unchanged" && File.read(own) == initial
    puts [when_changed, result[:status], dirty, retry_result[:status], retained, clean[:status]].inspect
  end

  # A location and a type are not an identity for a derivation. Keep
  # the token length fixed too, so a column-based key cannot rescue it.
  File.write(own, initial)
  write_source.call("'tea'.size")
  seen = []
  run = lambda do
    reader = project.call
    sources = {}
    CombinedParameters.evaluate(reader, methods, root, sources: sources)
    selected = sources.find { |decision, _| decision.method == "pack" }.last
    reached = reader.calls.select { _1.name == "size" }.map(&:reached)
    seen << [selected, reached]
    reader
  end
  result = CombinedParameters.settle(root, methods, run.call) do
    write_source.call("[1,2].size")
    run.call
  end
  raise seen.inspect unless seen.first.first == seen.last.first && seen.first.last != seen.last.last
  puts [result[:status], seen.first, seen.last].inspect

  if ENV["GRAPH_DIR"]
    require File.join(ENV.fetch("GRAPH_DIR"), "incremental_graph")
    eq = Inference::Equation
    integer = eq.new(["::Integer"], [], [])
    left, right = [seen.first, seen.last].map { _1.last.flatten.fetch(0) }
    rows = { left => integer, right => integer, site: eq.new([], [left], []),
             pack: eq.new([], [:site], []), display: eq.new([], [:pack], []) }
    graph = Inference::IncrementalGraph.new(rows)
    update = lambda do |changes|
      changes.each { |slot, row| row ? rows[slot] = row : rows.delete(slot) }
      touched = graph.replace(changes).to_set
      raise unless graph.snapshot == Inference::ResultGraph.new(rows).solve
      touched
    end
    before = graph.fetch(:display)
    raise unless update.call(site: eq.new([], [right], [])) == Set[:site, :pack, :display]
    raise unless graph.fetch(:display) == before
    raise unless update.call(left => nil) == Set[left]
    raise unless update.call(right => nil) == Set[right, :site, :pack, :display]
    raise if graph.fetch(:display).settled?
    update.call(right => integer)
    raise unless graph.fetch(:display) == before
    puts "retargeted, removed old and active suppliers, restored"
  end
end
