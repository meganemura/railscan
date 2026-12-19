# frozen_string_literal: true

# A slot is a union of normal values and other slots. An unknown input
# taints every consumer, even one with an independent concrete exit.
# This experimental solver never writes signatures or changes diagnostics.
require "set"

module Inference
  Equation = Data.define(:values, :dependencies, :gaps)
  Answer = Data.define(:values, :gaps) do
    def settled? = gaps.empty? && !values.empty?
  end

  class ResultGraph
    def initialize(equations)
      @equations = equations
    end

    # Rebuild from the current evidence. Old results must never be seeds
    # when a cycle loses its only grounded exit or gains an outside edge.
    def solve
      reverse = Hash.new { |h, k| h[k] = [] }
      @equations.each do |slot, equation|
        equation.dependencies.each { |dep| reverse[dep] << slot if @equations.key?(dep) }
      end
      seen = Set.new
      components = []
      finishing_order.reverse_each do |root|
        next unless seen.add?(root)

        members = [root]
        members.each do |slot|
          reverse[slot].each { |parent| members << parent if seen.add?(parent) }
        end
        components << members
      end

      answers = {}
      components.reverse_each do |members|
        local = members.to_set
        values = Set.new
        gaps = Set.new
        members.each do |slot|
          equation = @equations.fetch(slot)
          gaps.merge(equation.gaps)
          values.merge(equation.values)
          equation.dependencies.each do |dep|
            next if local.include?(dep)
            unless @equations.key?(dep)
              gaps << [:missing, dep].freeze
              next
            end

            child = answers.fetch(dep)
            values.merge(child.values)
            gaps.merge(child.gaps)
          end
        end
        # A seedless cycle proves no concrete return. Do not turn a
        # missing proof of termination into a claim that it cannot return.
        gaps << [:ungrounded, members.min_by(&:inspect)].freeze if values.empty? && gaps.empty?
        answer = Answer.new(values.freeze, gaps.freeze)
        members.each { |slot| answers[slot] = answer }
      end
      answers
    end

    private

    # First pass of Kosaraju. Use an explicit stack for long call chains.
    def finishing_order
      seen = Set.new
      order = []
      @equations.each_key do |root|
        stack = [[root, false]]
        until stack.empty?
          slot, done = stack.pop
          if done
            order << slot
          elsif seen.add?(slot)
            stack << [slot, true]
            @equations.fetch(slot).dependencies.each do |dep|
              stack << [dep, false] if @equations.key?(dep) && !seen.include?(dep)
            end
          end
        end
      end
      order
    end
  end
end
