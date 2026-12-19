# frozen_string_literal: true

# Ordinary Array operations, exact integer arguments and a normally
# returning operation. Constant space even for very large positions.
module ArrayGap
  def self.effect(length, op, index, removed: 0, count: 1)
    return unless [length, index, removed, count].all? { Integer === _1 } && length >= 0 && count >= 0
    start = index.negative? ? length + index : index
    case op
    when :store
      return :raises if start.negative?
      size = [length, start + 1].max
    when :splice
      return :raises if start.negative? || removed.negative?
      size = [length, start].max - [[length - start, 0].max, removed].min + count
    when :insert
      return { size: length, gap: 0 } if count.zero?
      start += 1 if index.negative?
      return :raises if start.negative?
      size = [length, start].max + count
    when :fill
      start = [0, start].max
      size = [length, start + count].max
    else return
    end
    { size:, gap: [start - length, 0].max }
  end

  # For a lower bound on length, absence of a possible gap is the
  # only transferable fact. A concrete post-length would be unsound.
  def self.may_pad?(floor, op, index, **options)
    row = effect(floor, op, index, **options)
    return true unless row
    return false if row == :raises
    row.fetch(:gap).positive?
  end
end
