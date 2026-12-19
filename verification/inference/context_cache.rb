# frozen_string_literal: true
require "json"
require "set"
require "tsort"

# Graph topology is immutable during contract invalidation. Treat an
# unavailable seed as an unknown exit, not as an impossible exit.
class ContextCache
  include TSort
  attr_reader :values, :components, :visits
  def tsort_each_node(&block) = @nodes.each_key(&block)
  def tsort_each_child(id,&block) = @nodes.fetch(id).fetch("deps").each(&block)

  def initialize(nodes)
    @nodes = nodes
    @components = strongly_connected_components
    @group = {}
    components.each_with_index { |ids,i| ids.each { @group[_1] = i } }
    @reverse = Array.new(components.size) { Set.new }
    @forward = Array.new(components.size) { Set.new }
    @used = Array.new(components.size) { Set.new }
    @watch = Hash.new { |h,k| h[k] = Set.new }
    @off = Set.new
    @values = {}
    @result = {}
    @nodes.each do |id,n|
      i = @group.fetch(id)
      n.fetch("deps").each do |to|
        j = @group.fetch(to)
        next if i == j
        raise unless j < i
        @reverse[j] << i
        @forward[i] << j
      end
      n.fetch("seeds").each do |seed|
        proof = seed.fetch("proof")
        proof.fetch("columns",[]).each do |col|
          next unless (adapter = col["fact"])
          @used[i] << ["adapter",adapter.fetch("model"),adapter.fetch("column")]
        end
        if (record = proof["record"])
          @used[i] << ["record",record.fetch("registration").fetch("name")]
        end
      end
      @used[i].each { @watch[_1] << i }
    end
    recompute(components.each_index)
  end

  def set_disabled(keys, full: false)
    replacement = keys.to_set
    if full
      @off = replacement
      return recompute(components.each_index)
    end
    delta = @off ^ replacement
    @off = replacement
    recompute(delta.flat_map { @watch.fetch(_1,[]).to_a })
  end

  def contracts = @watch.keys
  def recompute(initial)
    @visits = []
    scan = initial.is_a?(Enumerator)
    pending = initial.to_set unless scan
    work = if scan
             initial
           else
             Enumerator.new do |stream|
               until pending.empty?
                 i = pending.min
                 pending.delete(i)
                 stream << i
               end
             end
           end
    work.each do |i|
      members = components[i]
      @visits.concat(members)
      unknown = @used[i].intersect?(@off) || members.any? { @nodes[_1]["open"] }
      unknown ||= @forward[i].any? { @result.fetch(_1).nil? }
      answer = nil
      unless unknown
        local = members.flat_map { |id| @nodes[id].fetch("seeds").map { _1["value"] } }
        types = (local + @forward[i].flat_map { @result.fetch(_1) }).uniq.sort
        answer = types unless types.empty?
      end
      next if @result.key?(i) && @result[i] == answer
      @result[i] = answer
      members.each { @values[_1] = answer }
      pending.merge(@reverse[i]) unless scan
    end
    self
  end
end

if $PROGRAM_NAME == __FILE__
  before,withdrawn,out = ARGV.map(&:to_s)
  original,drop = [before,withdrawn].map { JSON.parse(File.read(_1)).fetch("nodes") }
  raise unless original.keys.sort == drop.keys.sort && original.all? { |id,n| n["deps"] == drop[id]["deps"] }
  cache = ContextCache.new(original)
  expected = original.transform_values { _1["answer"] }
  raise unless cache.values == expected
  key = ["adapter","Order","customer_id"]
  cache.set_disabled([key])
  changed = cache.visits
  raise unless cache.values == drop.transform_values { _1["answer"] }
  cache.set_disabled([key])
  raise unless cache.visits.empty?
  cache.set_disabled([])
  raise unless cache.values == expected
  restored = cache.visits
  p [original.size,cache.components.size,cache.contracts,changed.size,restored.size]
  File.write(out,JSON.pretty_generate({verified:false,key:,changed:,restored:,contracts:cache.contracts,
    invalidate:"discard cache for any topology, source, target, seed content or analysis change; switches only toggle known obligations"}))
end
