# frozen_string_literal: true

require_relative "array_gap"

# Replay actual MRI outcomes as equalities for the normalized model.
# Each successful result preserves the full order of surviving items.
rows = {}
counts = Hash.new(0)
(0..5).to_a.product((-8..8).to_a, (0..3).to_a, %i[store splice insert fill]).each do |n, i, k, op|
  (op == :splice ? [-1, 0, 1, 3, 6] : [0]).each do |deleted|
    input = (1..n).to_a
    a = input.dup
    added = Array.new(k) { 20 + _1 }
    expected = ArrayGap.effect(n, op, i, removed: deleted, count: k)
    begin
      case op
      when :store then a[i] = 20
      when :splice then a[i, deleted] = added
      when :insert then a.insert(i, *added)
      when :fill then a.fill(20, i, k)
      end
    rescue IndexError
      raise unless expected == :raises
      counts[:exception] += 1
      next
    end
    raise unless expected == { size: a.size, gap: a.count(nil) }
    if op == :insert && k.zero?
      raise unless a == input
      counts[:identity] += 1
      next
    end
    remove, values = case op
                     when :store then [1, [20]]
                     when :splice then [deleted, added]
                     when :fill then [k, Array.new(k, 20)]
                     when :insert then [0, added]
                     end
    key = [input, i, op == :insert, remove, values]
    value = a.map { _1 || 0 }
    raise if rows.key?(key) && rows[key] != value
    rows[key] = value
    counts[:normal] += 1
  end
end
puts File.read(File.join(__dir__, "ArrayGap.lean")), "open Sigfactory.ArrayGap"
rows.each do |(xs, i, insert, removed, added), result|
  start = "(offset #{xs.size} (#{i}) #{insert})"
  puts "example : splice 0 #{xs} #{start} #{removed} #{added} = (#{result} : List Nat) := by decide +kernel"
end
warn counts.merge(equalities: rows.size).inspect
