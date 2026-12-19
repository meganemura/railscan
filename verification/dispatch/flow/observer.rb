# A sealed constructor and an integer-returning observer are conditional
# premises. Foreign observers are a veto. Their possible returns are never
# used to authorize any downstream call.
require_relative "flow"

module Flow
  class Observer < Program
    SINK = :__receiver__
    def classes(nodes)
      @value, owner = nodes
      raise Unknown, "value" unless nodes.size == 2 && Prism::ClassNode === @value &&
        Prism::ConstantReadNode === @value.constant_path && !@value.superclass &&
        Prism::ClassNode === owner && owner.constant_path.slice != @value.constant_path.slice
      d = @value.body&.body
      raise Unknown, "observer" unless d&.one? && Prism::DefNode === d.first &&
        !d.first.parameters && !d.first.receiver && d.first.body&.body&.one? &&
        Prism::IntegerNode === d.first.body.body.first
      @observer = d.first.name
      @type = "::#{@value.constant_path.name}"
      raise Unknown, "core identity" if %w[::NilClass ::FalseClass ::TrueClass ::String ::Integer].include?(@type)
      [owner]
    end

    def initialize(text)
      super
      raise Unknown, "reserved" if @defs.key?(SINK)
      @code[SINK] = []
    end

    def atom(n, params)
      if Prism::CallNode === n && Prism::ConstantReadNode === n.receiver &&
          n.receiver.name == @value.constant_path.name && n.name == :new &&
          !n.arguments && !n.block && !n.safe_navigation?
        return @type
      end
      super
    end

    def partitions = @navigation ? %w[::NilClass ::FalseClass truthy] : super

    def instruction(n, params)
      if Prism::CallNode === n && n.name == @observer && Prism::LocalVariableReadNode === n.receiver
        raise Unknown, "observer shape" if n.block || n.arguments
        pos = n.location.start_offset
        @sites[pos] = [@observer, n.location.end_offset]
        receiver = atom(n.receiver, params)
        send_op = [[:call, pos, SINK, [receiver]]]
        return send_op unless n.safe_navigation?
        @navigation = true
        return [[:non_nil, n.call_operator_loc.start_offset, receiver, send_op, []]]
      end
      super
    end

    def analyze
      cert = super
      origins = cert[:live].filter_map do |i|
        name, args = cert[:frames][i]
        args.first if name == SINK
      end.uniq
      cert[:observer_inputs] = origins
      cert[:conditional_types]&.delete(SINK)
      cert[:open_obligations] << "normal_effect_free_observer_for_completion"
      cert[:open_obligations] += %w[ordinary_constructor fresh_nominal_class stable_observer]
      cert[:receiver_check] = if origins.empty?
        :no_send
      elsif origins == [@type]
        :conditional
      else
        cert[:conditional_types] = nil
        :foreign
      end
      cert
    end
  end
end
