# frozen_string_literal: true

# An executable finite model. A fresh array holds one Integer. The only
# observer is last. An escape can run arbitrary code on the escaped array.
# Objects cannot contain references to one another in this fragment.
require "set"

class ArrayEvidence
  def initialize
    @points = {}
    @unknown = Set.new
    @next_id = 0
  end

  def step(op, dst, src = nil)
    case op
    when :fresh
      @points[dst] = Set[@next_id]
      @next_id += 1
    when :copy
      @points[dst] = @points.fetch(src)
    when :maybe_copy
      @points[dst] = @points.fetch(dst) | @points.fetch(src)
    when :maybe_swap
      both = @points.fetch(dst) | @points.fetch(src)
      @points[dst] = @points[src] = both
    when :escape
      @unknown.merge(@points.fetch(dst))
    else raise ArgumentError, op.to_s
    end
  end

  def known?(name) = @unknown.disjoint?(@points.fetch(name))
end

# Keep possible equality between *names* rather than identifying objects
# by allocation sites. A conditional permutation preserves disequality.
class AliasEvidence
  def initialize
    @aliases = {}
    @unknown = Set.new
  end

  def step(op, dst, src = nil)
    case op
    when :fresh
      @aliases.each_value { _1.delete(dst) }
      @aliases[dst] = Set[dst]
      @unknown.delete(dst)
    when :copy, :maybe_copy
      return if src == dst
      incoming = @aliases.fetch(src).dup
      if op == :copy
        @aliases.each_value { _1.delete(dst) }
        @aliases[dst] = Set[dst]
        @unknown.delete(dst)
      end
      incoming.each do |name|
        @aliases.fetch(name).add(dst)
        @aliases.fetch(dst).add(name)
      end
      @unknown.add(dst) if @unknown.include?(src)
    when :swap, :maybe_swap
      rename = { dst => src, src => dst }
      before = @aliases.transform_values(&:dup)
      if op == :swap
        @aliases.each_value(&:clear)
        @unknown = @unknown.map { rename.fetch(_1, _1) }.to_set
      end
      before.each do |name, partners|
        after = @aliases.fetch(rename.fetch(name, name))
        partners.each { after.add(rename.fetch(_1, _1)) }
      end
      @unknown.merge([dst, src]) if op == :maybe_swap && (@unknown.include?(dst) || @unknown.include?(src))
    when :escape
      @unknown.merge(@aliases.fetch(dst))
    else raise ArgumentError, op.to_s
    end
  end

  def known?(name) = !@unknown.include?(name)
end

# Check the abstract heap against all branch choices in a concrete Ruby
# execution. A witness of escape appends an external Symbol to the array.
def fork_state(env)
  copies = {}.compare_by_identity
  env.transform_values { |obj| copies[obj] ||= obj.dup }
end

def concrete(ops, names)
  states = [names.to_h { [_1, [1]] }]
  ops.each do |op, dst, src|
    states = states.flat_map do |env|
      case op
      when :fresh then [env.merge(dst => [1])]
      when :copy then [env.merge(dst => env.fetch(src))]
      when :maybe_copy
        fork = fork_state(env)
        fork[dst] = fork.fetch(src)
        [env, fork]
      when :maybe_swap
        swapped = fork_state(env)
        swapped[dst], swapped[src] = swapped.fetch(src), swapped.fetch(dst)
        [env, swapped]
      when :escape
        env.fetch(dst) << :external
        [env]
      end
    end
  end
  states
end

def verify(names, length)
  alphabet = names.flat_map do |dst|
    [[:fresh, dst], [:escape, dst]] + (names - [dst]).flat_map do |src|
      [[:copy, dst, src], [:maybe_copy, dst, src]]
    end
  end
  names.combination(2) { |a, b| alphabet << [:maybe_swap, a, b] }
  counts = Hash.new(0)
  alphabet.repeated_permutation(length) do |ops|
    flow = ArrayEvidence.new
    names.each { flow.step(:fresh, _1) }
    ops.each { flow.step(*_1) }
    relation = AliasEvidence.new
    names.each { relation.step(:fresh, _1) }
    ops.each { relation.step(*_1) }
    states = concrete(ops, names)
    names.each do |name|
      known = states.all? { _1.fetch(name).last.is_a?(Integer) }
      proven = flow.known?(name)
      raise [ops, name].inspect if proven && !known
      raise [ops, name].inspect unless relation.known?(name) == known
      counts[:relational_gain] += 1 if relation.known?(name) && !proven
      counts[proven ? :proven : known ? :lost : :unsafe] += 1
      counts[:recovered_after_escape] += 1 if proven && ops.any? { _1.first == :escape }
    end
  end
  puts counts
end

if $PROGRAM_NAME == __FILE__
  verify(%i[a b], 4)
  verify(%i[a b c], 4) if ARGV.include?("--three")
end
