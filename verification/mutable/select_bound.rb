# frozen_string_literal: true

require_relative "each_bound"

# Array-completion values only. Break can return a different object.
# A redo can preserve the argument while invalidating the current slot.
module SelectBound
  ABSENT = Object.new.freeze

  def self.run(inputs, graph)
    table = EachBound.run(inputs, graph.map { |choices| choices.map(&:step) })
    return table if table[:unknown]
    slots = Hash.new { |h, pc| h[pc] = Set.new }
    inputs.each { |a| slots[0].add(a.first) unless a.empty? }
    selected = Set.new
    queue = slots[0].empty? ? [] : [0]
    may_break = false
    queue.each do |pc|
      graph.fetch(pc).each do |choice|
        step = choice.step
        if step.control == :break
          may_break = true
          next
        end
        next if step.control == :escape
        current = slots[pc]
        tail = table[:stock][pc]
        slot, rest = case step.write
                     in [:keep] then [current, tail]
                     in [:clear] then [Set[ABSENT], Set.new]
                     in [:shift] then [tail | [ABSENT], tail]
                     in [:replace, x] then [Set[x, ABSENT], Set.new]
                     in [:overwrite, x] then [Set[x], tail]
                     in [:append, x]
                       [current.include?(ABSENT) ? current | [x] : current, tail | [x]]
                     end
        if step.control == :redo
          following = slot
        else
          slot.each { selected.add(_1.equal?(ABSENT) ? nil : _1) } if choice.truthy
          following = rest
        end
        next if following.empty?
        target = slots[step.target]
        size = target.size
        target.merge(following)
        queue << step.target if target.size > size
      end
    end
    { selected:, may_break:, yielded: table.fetch(:values), slots:, table: }
  end
end
