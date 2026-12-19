# frozen_string_literal: true

# Carry value sets through local reads in one method. Only direct guards
# refine a binding. Preserve the skipped branch of conditional writes and
# discard stores from paths that already returned.
require_relative "truth_flow"

module Inference
  class LocalFlow
    include TruthFlow
    WRITES = [Prism::LocalVariableWriteNode, Prism::LocalVariableOperatorWriteNode,
              Prism::LocalVariableAndWriteNode, Prism::LocalVariableOrWriteNode,
              Prism::LocalVariableTargetNode].freeze

    def analyze(method)
      # A captured writer may execute later, after a new assignment.
      # Until the callback lifetime is known, keep the original analysis.
      @locals = {}
      @captured = method.breadth_first_search do |child|
        WRITES.include?(child.class) && child.depth.positive?
      end
      super
    end

    private

    def visit(node)
      return super if @captured || !node

      case node
      when Prism::LocalVariableReadNode
        Flow.new(@locals.fetch(node.name, UNKNOWN), [])
      when Prism::LocalVariableWriteNode
        result = visit(node.value)
        @locals[node.name] = result.normal
        result
      when Prism::IfNode, Prism::UnlessNode
        positive = node.is_a?(Prism::IfNode)
        alternate = positive ? node.subsequent : node.else_clause
        split(visit(node.predicate), local(node.predicate)) do |truth, _|
          visit(positive == truth ? node.statements : alternate)
        end
      when Prism::AndNode, Prism::OrNode
        split(visit(node.left), local(node.left)) do |truth, values|
          truth == node.is_a?(Prism::OrNode) ? Flow.new(values, []) : visit(node.right)
        end
      when Prism::LocalVariableAndWriteNode, Prism::LocalVariableOrWriteNode,
           Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOrWriteNode
        name = node.name if node.is_a?(Prism::LocalVariableAndWriteNode) || node.is_a?(Prism::LocalVariableOrWriteNode)
        stop = node.is_a?(Prism::LocalVariableOrWriteNode) || node.is_a?(Prism::InstanceVariableOrWriteNode)
        left = Flow.new(@locals.fetch(name, UNKNOWN), [])
        result = split(left, name) { |truth, values| truth == stop ? Flow.new(values, []) : visit(node.value) }
        @locals[name] = result.normal if name
        result
      when Prism::StatementsNode, Prism::ReturnNode, Prism::ParenthesesNode, Prism::ElseNode,
           Prism::InstanceVariableWriteNode
        super
      else
        # Arguments, destructuring, rescue bindings and interpolation
        # may write without appearing as a top-level local assignment.
        @locals.clear if !@locals.empty? && node.breadth_first_search { WRITES.include?(_1.class) }
        super
      end
    end

    def local(node)
      node.name if node.is_a?(Prism::LocalVariableReadNode)
    end

    def split(condition, name)
      saved = @locals
      stores = []
      normal = []
      returned = condition.returned
      condition.normal.group_by { !FALSEY.include?(_1) }.each do |truth, values|
        @locals = saved.dup
        @locals[name] = values if name
        branch = yield(truth, values)
        stores << @locals unless branch.normal.empty?
        normal |= branch.normal
        returned |= branch.returned
      end
      @locals = stores.reduce do |left, right|
        (left.keys & right.keys).to_h { |key| [key, left.fetch(key) | right.fetch(key)] }
      end || {}
      Flow.new(normal, returned)
    end
  end
end
