# frozen_string_literal: true

require_relative "local_exits"
require_relative "truth_flow"

module Inference
  # An ordinary send returns a callee result. Assignment saves the RHS
  # below receiver and arguments, discarding that result on completion.
  # Frame reflection and external mutation of local bindings are excluded.
  module WriterResult
    # Straight-line fallthrough with arbitrary effects, never an
    # alternate ordinary exit or a write to a local slot.
    PREFIX = (LocalExits::KNOWN + %i[setinstancevariable opt_aset opt_nil_p opt_not opt_neq]).freeze
    module_function

    # A structural subset with no dynamic send or constant resolution
    # before loading the operand. This still cannot exclude TracePoint.
    def quiet_prefix?(frame)
      return false unless frame
      frame[13].grep(Array)[0...-5].all? do |op|
        %i[putself putnil putobject putstring putchilledstring putobject_INT2FIX_0_
           putobject_INT2FIX_1_ getlocal_WC_0 getinstancevariable].include?(op.first)
      end
    end

    def projection(node, frame)
      return unless node.body.is_a?(Prism::StatementsNode)
      call = node.body.body.last
      return unless call.is_a?(Prism::CallNode) && call.attribute_write? &&
                    !call.safe_navigation? && !call.block
      return if node.breadth_first_search do |part|
        part.is_a?(Prism::ReturnNode) || (part.is_a?(Prism::CallNode) && TruthFlow::DYNAMIC.include?(part.name))
      end
      args = call.arguments.arguments
      rhs = args.last
      return unless frame && frame[12] == [] && (frame[11].keys - [:lead_num]).empty?
      code = frame[13].grep(Array)
      return if code.size < 5
      source, save, dispatch, discard, exit_op = code.last(5)
      return unless exit_op == [:leave] && discard == [:pop] && save == [:setn, args.size + 1]
      return unless [:opt_aset, :opt_send_without_block].include?(dispatch.first)
      info = dispatch.fetch(1)
      return unless info.values_at(:mid, :orig_argc) == [call.name, args.size]
      return unless info[:flag] == 16 || (info[:flag] == 20 && call.receiver.is_a?(Prism::SelfNode))
      prefix = code[0...-5]
      # A guard can transfer within the prefix. No edge may skip
      # evaluation of the saved operand or reach an earlier exit.
      return unless prefix.all? { |op| PREFIX.include?(op.first) && op.first != :leave }
      labels = {}
      pc = 0
      frame[13].each do |op|
        labels[op] = pc if op.is_a?(Symbol)
        pc += 1 if op.is_a?(Array)
      end
      prefix.each do |op, target|
        next unless LocalExits::BRANCH.include?(op)
        return unless labels.key?(target) && labels[target] <= prefix.size
      end
      if rhs.is_a?(Prism::LocalVariableReadNode)
        index = frame[10].index(rhs.name)
        return unless index && index < frame[11].fetch(:lead_num, 0)
        return unless node.parameters.requireds.fetch(index).is_a?(Prism::RequiredParameterNode)
        slot = frame[4].fetch(:local_size) + 2 - index
        return unless source == [:getlocal_WC_0, slot]
        return if prefix.include?([:setlocal_WC_0, slot])
        [:argument, index]
      elsif rhs.is_a?(Prism::SelfNode)
        [:receiver, "self"] if source == [:putself]
      elsif (type = TruthFlow::LITERALS[rhs.type])
        [:literal, type] if LocalExits.literal(*source.take(2)) == type
      end
    end
  end
end
