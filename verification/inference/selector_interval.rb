# frozen_string_literal: true

require_relative "joint_alias"

module Inference
  # Extract a straight-line selector interval from a single method.
  # Callers supply verified entry cell identities. Unconstrained parameters
  # may only be tested for truth. No read of a selector result is supported.
  class SelectorInterval
    J = JointAlias
    Unsupported = Class.new(StandardError)
    Site = Data.define(:digest, :offset)
    Plan = Data.define(:sequence, :results)

    def self.extract(source, cells)
      parsed = Prism.parse(source)
      return unless parsed.success? && parsed.value.statements.body.one?
      method = parsed.value.statements.body.first
      return unless method.is_a?(Prism::DefNode) && !method.receiver && method.body
      params = method.parameters
      return unless params && params.compact_child_nodes == params.requireds &&
                    params.requireds.all? { _1.is_a?(Prism::RequiredParameterNode) }
      names = params.requireds.map(&:name)
      return unless names.uniq == names && (cells.keys - names).empty? &&
                    cells.values.all? { _1.is_a?(AliasFrames::Cell) }
      digest = Digest::SHA256.hexdigest(source)
      env = names.to_h { |name| [name, cells.fetch(name) { J::Gate.new([digest, name]) }] }
      calls = []
      results = []
      atom = lambda do |node|
        case node
        when Prism::LocalVariableReadNode then env.fetch(node.name)
        when Prism::TrueNode then true
        when Prism::FalseNode, Prism::NilNode then false
        else raise Unsupported
        end
      end
      return unless method.body.is_a?(Prism::StatementsNode)
      method.body.body.each do |node|
        return unless node.is_a?(Prism::LocalVariableWriteNode) && !results.include?(node.name)
        rhs = node.value
        if rhs.is_a?(Prism::CallNode)
          return if rhs.receiver || rhs.block || !rhs.arguments
          args = rhs.arguments.arguments.map(&atom)
          calls << J::Call.new(Site.new(digest, rhs.location.start_offset), rhs.name, args.freeze)
          results << node.name
          env.delete(node.name)
        else
          env[node.name] = atom.call(rhs)
        end
      end
      return if calls.empty?
      # These facts are conditional on each selector being accepted by
      # AliasFrames in every verified world. An opaque call rejects the plan.
      Plan.new(J::Sequence.new(calls.freeze, true, true), results.freeze)
    rescue KeyError, Unsupported
      nil
    end
  end
end
