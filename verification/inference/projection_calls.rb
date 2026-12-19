# frozen_string_literal: true

require_relative "writer_result"
require_relative "dispatch_graph"

module Inference
  # A demand for a particular result operand, independent of the types
  # of the other arguments. Only a direct unmodified positional input
  # may be forwarded. A matching name alone never closes the domain.
  module ProjectionCalls
    module_function

    def forwarding(node)
      body = node.body
      return unless body.is_a?(Prism::StatementsNode) && body.body.one?
      call = body.body.first
      return unless call.is_a?(Prism::CallNode) && !call.attribute_write? &&
                    !call.safe_navigation? && !call.block && call.arguments &&
                    (!call.receiver || call.receiver.is_a?(Prism::SelfNode))
      params = node.parameters
      return unless params && params.compact_child_nodes.all? { _1.is_a?(Prism::RequiredParameterNode) }
      names = params.requireds.map(&:name)
      args = call.arguments.arguments
      return unless args.all? do |arg|
        arg.is_a?(Prism::LocalVariableReadNode) || arg.is_a?(Prism::ConstantReadNode) ||
          TruthFlow::LITERALS.key?(arg.type) && arg.type != :interpolated_string_node
      end
      slots = args.map { |arg| names.index(arg.name) if arg.is_a?(Prism::LocalVariableReadNode) }
      return if slots.compact.empty?
      { name: call.name, offset: call.location.start_offset - node.location.start_offset, slots: }
    end

    # Solve one send context. A projection represents an equality of
    # values on normal completion, not a globally inferred parameter type.
    def solve(caller_id, call, witnesses, evidence, required, inputs, stable_frames: [])
      site = DispatchGraph::Site.new(call.fetch(:offset), call.fetch(:name), true)
      origin = [*caller_id, site]
      bodies = [DispatchGraph::Body.new(*caller_id, [site])]
      witnesses.each do |id, index|
        slot = call.fetch(:slots)[index] if index.is_a?(Integer) && index >= 0
        value = inputs.fetch(slot, nil) if slot
        bodies << DispatchGraph::Body.new(*id, value ? [value] : [])
      end
      decision = DispatchGraph.new(bodies).solve({ origin => evidence }, required: { origin => required }).fetch(caller_id)
      # Dispatch stability does not establish that the original argument
      # is still in the local slot when the receiver or wrapper reads it.
      missing = [caller_id, *witnesses.map(&:first)] - stable_frames
      return decision if missing.empty?
      gaps = decision.checked.gaps | missing.map { [:frame, _1] }.to_set
      decision.with(checked: decision.checked.with(gaps: gaps.freeze))
    end
  end
end
