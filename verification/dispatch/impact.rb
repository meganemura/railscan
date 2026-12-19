# Dependencies for ordinary lookup in an already expanded chain.
# A VM mutation must be lowered to ALL changed cells and insertion gaps.
# An unclassified mutation dirties every site, including previously unseen ones.
module Impact
  def self.reads(epoch, receiver, selector, chain, table)
    deps = [[:entry, epoch], [:head, receiver], [:scope, epoch, selector]]
    previous = nil
    chain.each do |cursor, owner|
      deps << [:edge, previous, cursor]
      deps << [:slot, owner, selector]
      slot = table.fetch([owner, selector], :unknown)
      return [slot, deps] if Integer === slot && slot >= 0
      return unless slot == :absent
      previous = cursor
    end
    nil
  end

  def self.dirty?(record, writes)
    !record || !writes || writes.include?(:unknown) || record.last.intersect?(writes)
  end
end
