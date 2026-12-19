# frozen_string_literal: true

require_relative "result_graph"
require_relative "minimality"

module Inference
  # For fixed evidence only. A reported subset still has to pass fresh
  # regeneration, diagnostics, source coverage and dispatch checks.
  class ExportKernel
    Selection = Data.define(:claims, :blocked_by)

    def self.select(rows, confirmed)
      solved = ResultGraph.new(rows).solve
      reverse = Hash.new { |h, k| h[k] = [] }
      rejected = {}
      rows.each do |slot, row|
        answer = solved.fetch(slot)
        unless answer.settled? && answer.values == confirmed[slot]
          rejected[slot] = :unconfirmed
        end
        row.dependencies.each do |supplier|
          rejected[slot] = :missing unless rows.key?(supplier)
          reverse[supplier] << slot
        end
      end
      queue = rejected.keys
      queue.each do |failed|
        reverse.fetch(failed, []).each do |consumer|
          next if rejected.key?(consumer)
          rejected[consumer] = [:depends_on, failed]
          queue << consumer
        end
      end
      kept = solved.reject { |slot, _| rejected.key?(slot) }.transform_values(&:values)
      raise "uncertified projection" unless Minimality.valid?(rows, kept, Minimality.ranks(rows))
      Selection.new(kept, rejected)
    end
  end
end
