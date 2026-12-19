# frozen_string_literal: true

# Extract conditional equations for a single plain class in a fixture.
# A checker declaration alone cannot establish effective dispatch. The
# caller must supply a separate closed-world premise for each target.
require "prism"
require_relative "result_graph"

module Inference
  class NormalValues
    def initialize(text, file, closed: [])
      tree = Prism.parse(text)
      raise ArgumentError, "unread source" unless tree.success? && file["status"] == "typed"

      classes = tree.value.statements.body
      klass = classes.first
      unless classes.one? && klass.is_a?(Prism::ClassNode) && !klass.superclass &&
             klass.constant_path.is_a?(Prism::ConstantReadNode) && klass.body.is_a?(Prism::StatementsNode)
        raise ArgumentError, "expected one plain class"
      end
      @owner = "::#{klass.constant_path.name}"
      @closed = closed.to_set
      methods = klass.body.body
      raise ArgumentError, "dynamic class body" unless methods.all? { _1.is_a?(Prism::DefNode) && !_1.receiver }
      @definitions = methods.group_by { "#{@owner}##{_1.name}" }
      @calls = file.fetch("calls", []).group_by do |call|
        [call["method_name"], *call.fetch("start").values_at("line", "column"),
         *call.fetch("end").values_at("line", "column")]
      end
    end

    # The restricted grammar has exactly one input and never mutates it.
    # Split on Ruby truthiness and pass the same context through a call
    # only when its argument is exactly that input. Keep both public
    # contexts: an unobserved caller can supply either.
    def equations(contextual: true)
      rows = {}
      @definitions.each do |key, defs|
        method = defs.first
        args = method.parameters&.compact_child_nodes || []
        row = Equation.new([], [], [])
        if defs.size != 1
          row.gaps << [:redefinition, method.name]
        elsif !args.one? || !args.first.is_a?(Prism::RequiredParameterNode) || method.name == :initialize ||
              method.name.to_s.end_with?("=")
          row.gaps << [:unsupported_signature, method.name]
        else
          if contextual
            [true, false].each do |truth|
              slot = [key, truth]
              part = Equation.new([], [], [])
              read(method.body, part, args.first.name, truth)
              rows[slot] = part
              row.dependencies << slot
            end
          else
            read(method.body, row, args.first.name, nil)
          end
        end
        rows[key] = row
      end
      rows
    end

    private

    def read(node, row, input, truth)
      case node
      when nil, Prism::NilNode then row.values << "nil"
      when Prism::StringNode then row.values << "::String"
      when Prism::IntegerNode then row.values << "::Integer"
      when Prism::StatementsNode
        return reject(node, row) unless node.body.one?
        read(node.body.first, row, input, truth)
      when Prism::IfNode, Prism::UnlessNode
        return reject(node, row) unless node.predicate.is_a?(Prism::LocalVariableReadNode)
        return reject(node, row) unless node.predicate.name == input
        positive = node.is_a?(Prism::IfNode)
        alternate = positive ? node.subsequent : node.else_clause
        read(node.statements, row, input, truth) if truth.nil? || truth == positive
        read(alternate, row, input, truth) if truth.nil? || truth != positive
      when Prism::ElseNode then read(node.statements, row, input, truth)
      when Prism::CallNode then edge(node, row, input, truth)
      else reject(node, row)
      end
    end

    def reject(node, row)
      row.gaps << [node.type, node.location.start_line, node.location.start_character_column]
    end

    def edge(node, row, input, truth)
      args = node.arguments&.arguments
      return reject(node, row) if node.receiver || node.block || node.attribute_write? ||
                                  !args&.one? || !args.first.is_a?(Prism::LocalVariableReadNode) || args.first.name != input

      loc = node.location
      target = "#{@owner}##{node.name}"
      calls = @calls.fetch([node.name.to_s, loc.start_line, loc.start_character_column,
                            loc.end_line, loc.end_character_column], [])
      call = calls.first
      unless calls.one? && call["kind"] == "typed" && !call["built"] && call["node"] == "send" &&
             call["receiver_type"] == "self" && call["self_type"] == @owner && call["method_decls"] == [target]
        return reject(node, row)
      end

      row.dependencies << (truth.nil? ? target : [target, truth])
      row.gaps << [:open_dispatch, target] unless @closed.include?(target)
    end
  end
end
