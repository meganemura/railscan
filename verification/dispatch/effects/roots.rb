require_relative "../flow/flow"

# A supplied closed graph of callback capabilities at one fire point.
# Each leaf is an append destination. Edges denote alternatives. Missing
# facts, including opaque callbacks, must never denote an empty edge set.
class Roots
  Proof = Data.define(:epoch, :dependencies, :destinations, :ranks) do
    def valid?(snapshot, epoch:)
      return false unless self.epoch == epoch
      dependencies.all? { |k,v| snapshot.key?(k) && snapshot[k] == v }
    end
  end

  def self.resolve(graph, epoch:)
    return unless Integer === epoch
    todo = [:registry]
    seen = {}
    targets = []
    rules = [[:registry, []]]
    todo.each do |key|
      next if seen.key?(key)
      row = graph[key]
      return unless Array === row
      kind, *args = row
      case kind
      when :append
        return unless args.one? && Integer === args.first && args.first >= 0
        targets << args.first
      when :edges
        # An empty list requires an explicitly closed, inert callback.
        return unless args.all? { Symbol === _1 }
        args.each do |dst|
          rules << [dst, [key]]
          todo << dst
        end
      else return
      end
      seen[key] = row.dup.freeze
    end
    ranks = Flow.solve(rules)
    raise unless ranks.keys.sort == seen.keys.sort
    Proof.new(epoch,seen.freeze,targets.uniq.sort.freeze,ranks.freeze)
  end
end
