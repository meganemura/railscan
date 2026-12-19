# frozen_string_literal: true

require_relative "result_graph"
require_relative "minimality"

# An element proof needs more than a type at construction: callers can
# retain the argument and an accessor can expose it before iteration.
# Treat every missing assumption as a gap. This models the frontiers;
# it does not assert that any application has discharged them.
class CollectionOrigin
  Feed = Data.define(:element, :complete, :stable)
  def initialize(feeds:, closed:, dispatch:, reader_safe:, iteration_safe:)
    @feeds = feeds
    @closed = closed
    @dispatch = dispatch
    @reader_safe = reader_safe
    @iteration_safe = iteration_safe
  end

  def analyze
    gaps = []
    gaps << :unseen_constructor unless @closed == true
    gaps << :unknown_dispatch unless @dispatch == true
    gaps << :escaped_reader unless @reader_safe == true
    gaps << :iteration_mutation unless @iteration_safe == true
    gaps << :no_sources if @feeds.empty?
    @feeds.each do |key, edge|
      gaps << [:external, key] unless edge.complete == true && edge.element
      gaps << [:retained, key] unless edge.stable == true
    end
    eq = Inference::Equation
    rows = {
      input: eq.new(@feeds.values.filter_map(&:element), [], gaps),
      assign: eq.new([], [:input, :assign], []),
      stop: eq.new([], [:assign, :assign], []),
      issues: eq.new([], [:assign], [])
    }
    solved = Inference::ResultGraph.new(rows).solve
    claims = solved.select { |_, answer| answer.settled? }.transform_values(&:values)
    raise unless Inference::Minimality.valid?(rows, claims, Inference::Minimality.ranks(rows))
    solved
  end
end

if $PROGRAM_NAME == __FILE__
  class Box
    attr_reader :items
    def initialize(items) = @items = items
    def run = items.map { pass(_1, true) }
    def pass(item, again) = again ? pass(item, false) : item.class
  end

  [true, false].repeated_permutation(4) do |closed, dispatch, reader_safe, iteration_safe|
    [true, false].repeated_permutation(2) do |stable, complete|
      items = [1]
      box = Box.new(items)
      items << :outside unless stable
      box.items << :outside unless reader_safe
      values = box.run
      feeds = { filtered: CollectionOrigin::Feed.new("Integer", true, true),
                singleton: CollectionOrigin::Feed.new("Integer", complete, stable) }
      result = CollectionOrigin.new(feeds:, closed:, dispatch:, reader_safe:, iteration_safe:).analyze
      should_accept = [closed, dispatch, reader_safe, iteration_safe, stable, complete].all?
      raise unless result.values.all? { _1.settled? == should_accept }
      raise unless !should_accept || values == [Integer]
      raise unless stable && reader_safe || values.include?(Symbol)
    end
  end
  puts "64 boundary combinations checked"
end
