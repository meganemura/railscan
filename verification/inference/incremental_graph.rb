# frozen_string_literal: true

# Recompute only the old reverse closure of changed equations. Any new
# path to a change has a first changed vertex. The prefix to that vertex
# was already present, including references to missing definitions.
require_relative "result_graph"

module Inference
  class IncrementalGraph
    def initialize(equations)
      @equations = {}
      @reverse = {}
      @answers = {}
      replace(equations)
    end

    def fetch(slot) = @answers.fetch(slot)
    def snapshot = @answers.dup.freeze
    def equations = @equations.dup.freeze

    # For callers without a complete change journal, compare the entire
    # input snapshot. Absence is a deletion, never permission to reuse.
    def reconcile(current)
      edits = current.dup
      @equations.each_key { |slot| edits[slot] = nil unless current.key?(slot) }
      replace(edits)
    end

    # A nil row deletes the slot. Stage the entire edit, including all
    # evidence changes, before exposing any of the new answers.
    def replace(changes)
      edits = {}
      changes.each do |key, value|
        raise ArgumentError, "expected an equation or deletion" unless value.nil? || value.is_a?(Equation)
        next if @equations.key?(key) && @equations.fetch(key) == value
        row = copy(value)
        edits[copy(key)] = row unless @equations[key] == row
      end
      touched = edits.keys
      seen = touched.to_set
      touched.each do |key|
        @reverse[key]&.each { |caller| touched << caller if seen.add?(caller) }
      end
      return touched.freeze if touched.empty?

      fragment = {}
      touched.each do |key|
        row = edits.fetch(key) { @equations.fetch(key) }
        next unless row
        fragment[key] = row
        row.dependencies.each do |dep|
          next if seen.include?(dep) || fragment.key?(dep)
          # No outside slot can depend on this region. Pin its previous
          # answer, including blockers. Missing slots stay absent.
          answer = @answers[dep] or next
          fragment[dep] = Equation.new(answer.values, [], answer.gaps)
        end
      end
      fresh = ResultGraph.new(fragment).solve

      edits.each do |key, row|
        @equations.delete(key)&.dependencies&.each do |dep|
          users = @reverse.fetch(dep)
          users.delete(key)
          @reverse.delete(dep) if users.empty?
        end
        next unless row
        @equations[key] = row
        row.dependencies.each { |dep| (@reverse[dep] ||= Set.new) << key }
      end
      touched.each do |key|
        if fresh.key?(key)
          @answers[key] = fresh.fetch(key)
        else
          @answers.delete(key)
        end
      end
      touched.freeze
    end

    private

    # Callers can reuse and mutate their input arrays. In particular, a
    # later change to a nested target must not rewrite the previous graph.
    def copy(value)
      case value
      when Equation
        unless [value.values, value.dependencies, value.gaps].all? { _1.is_a?(Array) || _1.is_a?(Set) }
          raise ArgumentError, "missing evidence collection"
        end
        Equation.new(copy(value.values.to_a), copy(value.dependencies.to_a.uniq), copy(value.gaps.to_a))
      when Hash then value.to_h { |k, v| [copy(k), copy(v)] }.freeze
      when String then value.dup.freeze
      when Array then value.map { copy(_1) }.freeze
      when Data then value.class.new(*value.members.map { copy(value.public_send(_1)) })
      when nil, Symbol, Integer, true, false then value
      else raise ArgumentError, "unsupported evidence item"
      end
    end
  end
end
