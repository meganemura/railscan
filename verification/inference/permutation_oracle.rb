# frozen_string_literal: true

require "sigfactory"
literal = Struct.new(:children).new([])
buffer = Sigfactory::ReceiverPaths::YieldBuffer
random = Random.new(1522)
1000.times do
  size = random.rand(0..25)
  cells = Array.new(size) { random.rand(3).zero? }
  edges = Array.new(size) { buffer.new(literal, []) if random.rand(2).zero? }
  heap = buffer.new(literal, [])
  heap.splice(0, 0, size, cells)
  edges.each_with_index { |edge, i| heap.slots[i] = edge if edge }
  20.times do
    if random.rand(3).zero?
      heap.permute(nil)
      cells.reverse!
      edges.reverse!
    else
      k = random.rand(-100..100)
      heap.permute(k)
      cells.rotate!(k)
      edges.rotate!(k)
    end
    raise unless heap.floor == size && heap.unsafe? == cells.any?
    edges.each_with_index do |edge, i|
      raise unless heap.slots[i].equal?(edge)
      probe = heap.copy_buffer
      probe.splice(i+1, size, 0, false)
      probe.splice(0, i, 0, false)
      raise unless probe.unsafe? == cells.fetch(i)
    end
  end
end
puts "20,000 permutations matched"
