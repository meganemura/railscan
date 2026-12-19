# frozen_string_literal: true

require "sigfactory"

rng = Random.new(1522)
flow = Sigfactory::ReceiverPaths.new({}, ->(_) { false })
literal = Struct.new(:children).new([])
200.times do
  size = rng.rand(2..30)
  cells = Array.new(size) { Sigfactory::ReceiverPaths::YieldBuffer.new(literal, []) }
  cells.each do |cell|
    cell.splice(0, 0, 4, [false, true, false, true])
    4.times { |k| cell.slots[k] = cells.sample(random: rng) if rng.rand(3).positive? }
  end
  roots = { first: cells.first, alias_of_first: cells.first, second: cells.last }
  snapshot = flow.send(:fork_heap, roots)
  pairs = roots.values.zip(snapshot.values)
  copies = {}
  until pairs.empty?
    old, fresh = pairs.pop
    raise if cells.include?(fresh)
    if copies.key?(old)
      raise unless copies.fetch(old).equal?(fresh)
      next
    end
    raise if copies.value?(fresh)
    copies[old] = fresh
    raise unless old.slots.keys.sort == fresh.slots.keys.sort
    old.slots.each { |k, v| pairs << [v, fresh.slots.fetch(k)] }
  end
  model = copies.keys.to_h { |cell| [cell, cell.slots.dup] }
  100.times do
    a, b = Array.new(2) { copies.keys.sample(random: rng) }
    k = rng.rand(4)
    model.fetch(a)[k] = b
    copies.fetch(a).slots[k] = copies.fetch(b)
    x = roots.fetch(:first)
    y = snapshot.fetch(:first)
    10.times do
      edge = rng.rand(4)
      x = model.fetch(x)[edge]
      y = y.slots[edge]
      raise unless copies[x].equal?(y)
      break unless x
    end
  end
  copies.each_value { flow.send(:escape, _1) }
  copies.each_key do |old|
    raise unless old.floor == 4
    old.splice(3, 1, 0, false)
    old.splice(1, 1, 0, false)
    raise if old.unsafe?
  end
end
puts "20,000 graph updates matched"
