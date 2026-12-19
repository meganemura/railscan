# Finite, closed transition systems only. Inputs are semantic identities,
# never owner names or source positions. This does not certify extraction.
module Closure
  def self.domain(entries, graph)
    return :unknown_domain unless entries.is_a?(Array) && !entries.empty?
    todo = entries.dup
    seen = {}
    hits = {}
    todo.each do |s|
      next if seen[s]
      seen[s] = true
      state = graph[s]
      return :unknown_effect unless state && state[:next].is_a?(Array)
      todo.concat(state[:next])
      next if state[:send] == false
      return :unknown_domain unless state[:send] == true && state[:chain].is_a?(Array)
      # Unknown tail cannot affect the head of an ordinary lookup.
      id = state[:chain].find { |slot| slot != :absent }
      return :unknown_lookup unless id.is_a?(Integer) && id >= 0
      hits[id] = true
    end
    return :no_send if hits.empty?
    hits.keys.sort
  end

  def self.check(entries, graph, required)
    domain = self.domain(entries, graph)
    return domain unless domain.is_a?(Array)
    return :missing_witness unless (domain - required).empty?
    return :stale_witness unless (required - domain).empty?
    domain
  end
end
