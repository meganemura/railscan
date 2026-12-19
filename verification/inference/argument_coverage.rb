# frozen_string_literal: true

require_relative "result_graph"
require "prism"

module Inference
  # Retain every alternative before asking a checker to instantiate
  # a type parameter. Leaf evidence is supplied by an independent proof
  # for this exact source. A missing branch or context prevents export.
  class ArgumentCoverage
    def initialize
      @rows = {}
    end

    def add(context, expression, &leaf)
      key = [:context, context]
      raise ArgumentError, "duplicate context" if @rows.key?(key)
      child = visit(context, expression, &leaf)
      @rows[key] = Equation.new([], [child], [])
    end

    def export?(required:, closed:)
      return false unless closed == true && required.is_a?(Array) && !required.empty?
      slots = required.map { [:context, _1] }
      return false unless slots.uniq.size == slots.size &&
                          slots.to_set == @rows.keys.select { _1.first == :context }.to_set
      answers = ResultGraph.new(@rows).solve
      slots.all? { answers.fetch(_1).settled? }
    end

    private

    def visit(context, node, &leaf)
      key = [:expr, context, node&.location&.start_offset, node&.location&.end_offset, node&.type]
      parts = case node
              when Prism::IfNode then [node.statements, node.subsequent]
              when Prism::UnlessNode then [node.statements, node.else_clause]
              when Prism::ElseNode then [node.statements]
              when Prism::ParenthesesNode then [node.body]
              when Prism::StatementsNode then [node.body.last]
              when Prism::OrNode, Prism::AndNode then [node.left, node.right]
              end
      @rows[key] = if parts
                     Equation.new([], parts.map { visit(context, _1, &leaf) }, [])
                   elsif node && (origin = leaf.call(node)) && origin.is_a?(String) &&
                         origin.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/)
                     Equation.new([origin], [], [])
                   else
                     Equation.new([], [], [[:unknown, key]])
                   end
      key
    end
  end
end
