# frozen_string_literal: true
require_relative "fresh_append"
require_relative "frozen_gateway"

module ComposeRecords
  module_function

  ROW = <<~'APP'
    class Entry
      def initialize(payload:)
        @fields = {}
        @fields[:primary] = payload
        @fields.freeze
      end
      attr_reader :fields
      def data
        fields.fetch(:primary)
      end
    end
  APP
  BUFFER = <<~'APP'
    class Buffer
      def pair(item)
        append(list: [nil], item: item)
      end
      private
      def append(list:, item:)
        list << item
      end
    end
  APP
  CLIENT = <<~'APP'
    class Report
      def names
        Buffer.new.pair(Entry.new(payload: "one").data)
      end
      def counts
        Buffer.new.pair(Entry.new(payload: 2).data)
      end
      def label
        names.last
      end
      def count
        counts.last
      end
      def labels
        [label, label].map { |s| s.upcase }
      end
      def widths
        labels.map { |word| word.size }
      end
      def total
        count + 1
      end
    end
  APP

  def dependencies(source)
    host = Prism.parse(source).value.statements.body.first
    methods = host.body.body
    names = methods.map(&:name)
    methods.to_h do |fn|
      nodes = [fn.body]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      calls = nodes.grep(Prism::CallNode).select { !_1.receiver && names.include?(_1.name) }
      [fn.name.to_s,calls.map { _1.name.to_s }.uniq]
    end
  end

  def buffer_rbs(base,proof)
    return base unless proof
    var = proof[:args].first
    raise unless proof[:args].one? && proof[:result].last == var
    base.sub(/def pair: \(untyped (\w+)\) (.*) -> untyped$/) do
      "def pair: [#{var}] (#{var} #{$1}) #{$2} -> [#{proof[:result].join(", ")}]"
    end
  end

  # The witness covers the constructor argument to the generic method.
  # Exclude an unknown argument even if a checker drops it from a union.
  def update(client,bodies,dependencies)
    client.gsub(/(def (\w+): .* -> )(untyped|::Array\[untyped\])$/) do |before|
      prefix,name,prior = $1,$2,$3
      next before unless dependencies.fetch(name).all? { |dep| bodies.fetch(dep).match?(/\A(?:::\w+|\[nil, ::\w+\]|::Array\[::\w+\])\z/) }
      type = bodies.fetch(name)
      next before unless type&.match?(/\A(?:::\w+|\[nil, ::\w+\]|::Array\[::\w+\])\z/)
      next before if prior != "untyped" && !type.start_with?("::Array[")
      prefix + type
    end
  end
end
