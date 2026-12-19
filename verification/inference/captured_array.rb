# frozen_string_literal: true

require_relative "heap_evidence"

# Explicit slots are valid only for a private owner with known identity,
# known store semantics, and no other observer. Unknown retention counts
# as escape immediately.
class CapturedArray
  def initialize
    @heap = AliasEvidence.new
    @heap.step(:fresh, :a)
    @heap.step(:fresh, :b)
    @heap.step(:fresh, :slot)
  end

  def step(op)
    case op
    when :save_a then @heap.step(:copy, :slot, :a)
    when :save_b then @heap.step(:copy, :slot, :b)
    when :maybe_save then @heap.step(:maybe_copy, :slot, :a)
    when :write then @heap.step(:escape, :slot)
    when :unknown_owner then @heap.step(:escape, :slot)
    when :alias then @heap.step(:copy, :b, :a)
    when :reset then @heap.step(:fresh, :a)
    when :clear then @heap.step(:fresh, :slot)
    else raise ArgumentError
    end
  end

  def known = %i[a b].map { @heap.known?(_1) }
end

class Holder
  def save(value) = @array = value
  def clear = @array = nil
  def write = @array&.push(:outside)
end

def run(ops, flags)
  a = [1]
  b = [1]
  holder = Holder.new
  ops.each do |op|
    case op
    when :save_a then holder.save(a)
    when :save_b then holder.save(b)
    when :maybe_save then holder.save(a) if flags.next
    when :write, :unknown_owner then holder.write
    when :alias then b = a
    when :reset then a = [1]
    when :clear then holder.clear
    end
  end
  [a.last, b.last]
end

if $PROGRAM_NAME == __FILE__
  ops = %i[save_a write]
  raise unless run(ops, [].each).first == :outside
  counts = Hash.new(0)
  %i[save_a save_b maybe_save write unknown_owner alias reset clear].repeated_permutation(5) do |path|
    proof = CapturedArray.new
    path.each { proof.step(_1) }
    states = [true, false].repeated_permutation(path.count(:maybe_save)).map { run(path, _1.each) }
    proof.known.each_with_index do |safe, index|
      expected = states.all? { _1.fetch(index).is_a?(Integer) }
      raise [path, index].inspect unless safe == expected
      counts[safe ? :known : :withdraw] += 1
    end
  end
  puts counts
end
