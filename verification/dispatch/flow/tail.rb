# Trace origins to a terminal receiver expression. Stop BEFORE dispatch.
# A terminal can run arbitrary code. Nothing here assumes a normal return.
require_relative "flow"

module Flow
  class Tail < Program
    def initialize(text, sink)
      @sink = sink
      super(text)
    end

    def instruction(n, params)
      if Prism::CallNode === n && n.name == @sink && Prism::LocalVariableReadNode === n.receiver
        raise Unknown, "terminal" if n.block || n.arguments || n.safe_navigation?
        pos = n.location.start_offset
        @sites[pos] = [n.name, n.location.end_offset]
        return [[:call, pos, :boundary, [atom(n.receiver, params)]]]
      end
      super
    end

    def analyze
      raise Unknown, "reserved" if @defs.key?(:boundary)
      count = @formals.fetch(:start).size
      raise Unknown, "budget" if count > 8
      paths = [false, true].repeated_permutation(count).map do |bits|
        values = bits.each_with_index.map { |truth, i| [i, truth] }
        name = :start
        seen = {}
        steps = []
        loop do
          raise Unknown, "cycle" if seen[[name, values]]
          seen[[name, values]] = true
          flags = values.map { |_, t| t ? "truthy" : "falsey" }
          guards = []
          selected = select(@code.fetch(name), flags, guards)
          raise Unknown, "continuation" if selected.size > 1
          site, target, = selected.first
          steps << [name, values, guards, site]
          break {bits:, steps:, send: false} unless site
          args = @args.fetch(site).map { values.fetch(_1) }
          if target == :boundary
            break {bits:, steps:, send: true, parameter: args.first.first}
          end
          name, values = target, args
        end
      end
      {source_sha256: @sha, owner: @owner, sink: @sink, paths:, certified: false}
    end

    private

    def statements(body, params)
      code = super
      @args ||= {}
      code.each do |op, site, _, args, _|
        next unless op == :call
        raise Unknown, "only parameter copies" unless args.all? { Integer === _1 }
        @args[site] = args
      end
      code
    end
  end
end
