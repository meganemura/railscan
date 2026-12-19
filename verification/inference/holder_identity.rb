# frozen_string_literal: true

require_relative "captured_array"

# A slot belongs to a concrete holder. A replacement on one holder
# does not kill the reference held by a second instance of that class.
def check(shared, save_order, writer)
  a = [1]
  b = [1]
  first = Holder.new
  second = shared ? first : Holder.new
  owners = [first, second]
  heap = AliasEvidence.new
  slots = shared ? [:first, :first] : [:first, :second]
  %i[a b first second].each { heap.step(:fresh, _1) }
  save_order.each do |index|
    owners.fetch(index).save([a, b].fetch(index))
    heap.step(:copy, slots.fetch(index), %i[a b].fetch(index))
  end
  owners.fetch(writer).write
  heap.step(:escape, slots.fetch(writer))
  predicted = %i[a b].map { heap.known?(_1) }
  actual = [a, b].map { _1.last.is_a?(Integer) }
  raise unless predicted == actual
  actual
end

if $PROGRAM_NAME == __FILE__
  [0, 1].permutation.each do |order|
    [0, 1].each do |writer|
      distinct = check(false, order, writer)
      shared = check(true, order, writer)
      unknown = distinct.zip(shared).map(&:all?)
      puts [order, writer, distinct, shared, unknown].inspect
    end
  end
end
