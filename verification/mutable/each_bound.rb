# frozen_string_literal: true

# A finite upper bound, independent of trace length. Distinguish the
# current block argument from values remaining in shared storage.
# This does not decide whether the iteration completes normally.
module EachBound
  def self.run(inputs, graph)
    return { unknown: :inputs } if inputs.empty?
    initial = inputs.reject(&:empty?)
    held = Hash.new { |h, k| h[k] = Set.new }
    stock = Hash.new { |h, k| h[k] = Set.new }
    initial.each do |input|
      held[0].add(input.first)
      stock[0].merge(input.drop(1))
    end
    queue = initial.empty? ? [] : [0]
    queue.each do |pc|
      return { unknown: :effect } unless pc.is_a?(Integer) && pc >= 0
      steps = graph[pc]
      return { unknown: :effect } unless steps.is_a?(Array) && !steps.empty?
      steps.each do |step|
        # Stock covers indices strictly beyond the current cursor.
        # Overwriting the current element cannot add to that suffix.
        # Neither can a shift, which moves later values to the left.
        after = case step.write
                in [:keep] | [:shift] then stock[pc]
                in [:clear] then Set.new
                in [:replace, _] then Set.new
                in [:append, value] then stock[pc] | [value]
                in [:overwrite, _] then stock[pc]
                else return { unknown: :write }
                end
        case step.control
        when :break, :escape then next
        when :redo then argument = held[pc]
        when :next, :normal
          argument = after
        else return { unknown: :control }
        end
        next if argument.empty?
        target = step.target
        size = held[target].size + stock[target].size
        held[target].merge(argument)
        stock[target].merge(after)
        queue << target if held[target].size + stock[target].size > size
      end
    end
    { values: held.values.reduce(Set.new, :|), held:, stock: }
  end
end
