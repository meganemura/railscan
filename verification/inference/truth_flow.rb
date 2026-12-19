# frozen_string_literal: true

# A normal value can have unknown class and known truthiness. Ruby && and
# || return an operand, even for a class that redefines #!. Keep false
# and nil distinct, and never infer a type from the use of an operand.
require "prism"

module Inference
  module TruthFlow
    FALSEY = %w[nil false].freeze
    UNKNOWN = [*FALSEY, :truthy].freeze
    LITERALS = { true_node: "true", false_node: "false", nil_node: "nil",
                 string_node: "::String", interpolated_string_node: "::String",
                 integer_node: "::Integer", float_node: "::Float", symbol_node: "::Symbol" }.freeze
    DYNAMIC = %i[eval binding instance_eval class_eval module_eval send __send__ public_send].freeze
    Flow = Data.define(:normal, :returned) do
      def exits = normal | returned
    end
    module_function

    # Assumes ordinary evaluation without injected returns. Opaque
    # subtrees may call anything, mutate state, diverge or raise. If
    # they can also return from the enclosing method, refuse the frame.
    def analyze(method)
      return if method.parameters && escape?(method.parameters)
      return if method.breadth_first_search { _1.is_a?(Prism::CallNode) && DYNAMIC.include?(_1.name) }

      catch(:unsupported) { visit(method.body).exits }
    end

    def escape?(node)
      node.breadth_first_search { _1.is_a?(Prism::ReturnNode) }
    end

    def visit(node)
      return Flow.new(["nil"], []) unless node
      literal = LITERALS[node.type]
      if literal
        throw :unsupported if node.is_a?(Prism::InterpolatedStringNode) && escape?(node)
        return Flow.new([literal], [])
      end

      case node
      when Prism::StatementsNode
        flow = Flow.new(["nil"], [])
        node.body.each do |step|
          break if flow.normal.empty?
          part = visit(step)
          flow = Flow.new(part.normal, flow.returned | part.returned)
        end
        flow
      when Prism::ParenthesesNode
        visit(node.body)
      when Prism::ElseNode
        visit(node.statements)
      when Prism::ReturnNode
        args = node.arguments&.arguments || []
        throw :unsupported if args.size > 1 || args.first.is_a?(Prism::SplatNode)
        Flow.new([], visit(args.first).exits)
      when Prism::IfNode, Prism::UnlessNode
        condition = visit(node.predicate)
        positive = node.is_a?(Prism::IfNode)
        other = positive ? node.subsequent : node.else_clause
        branches = condition.normal.map { |value| !FALSEY.include?(value) == positive }.uniq
        branches.reduce(Flow.new([], condition.returned)) do |flow, take|
          part = visit(take ? node.statements : other)
          Flow.new(flow.normal | part.normal, flow.returned | part.returned)
        end
      when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode
        visit(node.value)
      when Prism::OrNode, Prism::AndNode
        short(visit(node.left), node.right, node.is_a?(Prism::OrNode))
      when Prism::LocalVariableOrWriteNode, Prism::InstanceVariableOrWriteNode
        short(Flow.new(UNKNOWN, []), node.value, true)
      when Prism::LocalVariableAndWriteNode, Prism::InstanceVariableAndWriteNode
        short(Flow.new(UNKNOWN, []), node.value, false)
      else
        throw :unsupported if escape?(node)
        Flow.new(UNKNOWN, [])
      end
    end

    def short(left, right, stop)
      keep, continue = left.normal.partition { |value| !FALSEY.include?(value) == stop }
      return left if continue.empty?

      tail = visit(right)
      Flow.new(keep | tail.normal, left.returned | tail.returned)
    end
  end
end
