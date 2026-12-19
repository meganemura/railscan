# frozen_string_literal: true

require "set"

module Inference
  # A closed solution proves an upper bound. Every included alternative
  # also needs a finite derivation from an actual source, even in a cycle.
  module Minimality
    module_function

    def ranks(rows)
      reverse = Hash.new { |h, k| h[k] = [] }
      queue = []
      rows.each do |name, row|
        row.dependencies.each { reverse[_1] << name }
        row.values.each { queue << [name, _1, 0] }
      end
      proof = {}
      queue.each do |name, value, depth|
        next if proof.key?([name, value])
        proof[[name, value]] = depth
        reverse.fetch(name, []).each { queue << [_1, value, depth + 1] }
      end
      proof
    end

    # Claims may be partial, but must be closed over their suppliers.
    def valid?(rows, claims, proof)
      claims.all? do |name, values|
        row = rows[name]
        next false unless row && row.gaps.empty? && !values.empty?
        next false unless row.values.all? { values.include?(_1) }
        next false unless row.dependencies.all? { |dep| claims[dep]&.subset?(values) }
        values.all? do |value|
          depth = proof[[name, value]]
          next false unless depth.is_a?(Integer) && depth >= 0
          next row.values.include?(value) if depth.zero?
          row.dependencies.any? do |dep|
            claims.fetch(dep).include?(value) && proof[[dep, value]] == depth - 1
          end
        end
      end
    end
  end
end
