# frozen_string_literal: true

require_relative "result_graph"
require_relative "string_exits"

module Inference
  # Work backwards from every leave. A demand is the top of stack
  # (nil) or a local index, just before an instruction. Calls can
  # produce arbitrary values. No access to a caller's local frame via
  # reflection, callbacks with a captured binding, or instrumentation.
  class LocalExits
    PASSTHROUGH = %i[anytostring checkkeyword expandarray getinstancevariable
                     objtostring opt_aref opt_empty_p opt_getconstant_path opt_le
                     opt_lt opt_ltlt opt_minus opt_mult opt_plus opt_regexpmatch2
                     opt_send_without_block pop putself].freeze
    BRANCH = %i[branchif branchunless branchnil jump].freeze
    KNOWN = PASSTHROUGH + BRANCH + %i[getlocal_WC_0 setlocal_WC_0 leave dup
                                     putchilledstring putstring putnil putobject
                                     putobject_INT2FIX_1_ putobject_INT2FIX_0_ concatstrings]

    def solve(frame)
      return unless frame && frame[9] == :method && frame[12] == []
      return if frame[11].key?(:opt) # multiple entry offsets
      labels = {}
      code = []
      frame[13].each do |op|
        case op
        when Integer then next
        when Symbol
          next if op.to_s.start_with?("RUBY_EVENT_")
          return if labels.key?(op)
          labels[op] = code.size
        when Array
          return unless KNOWN.include?(op.first)
          code << op
        else return
        end
      end
      parents = Array.new(code.size) { [] }
      queue = []
      return if code.empty?
      reachable = Set[0]
      order = [0]
      order.each do |i|
        op, arg = code.fetch(i)
        if op == :leave
          queue << [i, nil]
          next
        end
        if BRANCH.include?(op)
          return unless labels.key?(arg) && parents[labels[arg]]
          parents[labels[arg]] << i
          order << labels[arg] if reachable.add?(labels[arg])
        end
        next if op == :jump
        return unless parents[i + 1]
        parents[i + 1] << i
        order << i + 1 if reachable.add?(i + 1)
      end
      return if queue.empty?
      rows = { exits: Equation.new([], queue.dup, []) }
      seen = queue.to_set
      queue.each do |pc, slot|
        values, deps, gaps = [], [], []
        gaps << [:entry, slot] if pc.zero? || parents[pc].empty?
        parents[pc].each do |i|
          op, arg = code.fetch(i)
          if slot
            deps << [i, op == :setlocal_WC_0 && arg == slot ? nil : slot]
          elsif op == :getlocal_WC_0
            deps << [i, arg]
          elsif op == :dup || op == :jump
            deps << [i, nil]
          elsif (type = LocalExits.literal(op, arg))
            values << type
          else
            gaps << [:unknown, i]
          end
        end
        rows[[pc, slot]] = Equation.new(values, deps, gaps)
        deps.each { queue << _1 if seen.add?(_1) }
      end
      ResultGraph.new(rows).solve.fetch(:exits)
    end


    def self.literal(op, arg = nil)
      case op
      when :putnil then "nil"
      when :putobject_INT2FIX_0_, :putobject_INT2FIX_1_ then "::Integer"
      when :concatstrings then "::String" if arg.is_a?(Integer) && arg.positive?
      when :putobject, :putstring, :putchilledstring
        { Symbol => "::Symbol", Integer => "::Integer", String => "::String",
          TrueClass => "true", FalseClass => "false", NilClass => "nil" }[arg.class]
      end
    end
  end
end
