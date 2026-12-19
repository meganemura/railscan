# Independent Ruby control for nested ||=. No application code or Rails boot.
class NestedCache
  attr_reader :value, :completed
  def initialize
    @completed = []
  end
  def results
    v = (@value ||= yield)
    @completed << v
    v
  end
end

[false,true].each do |aborts|
  c = NestedCache.new
  inner = Object.new
  outer = []
  begin
    value = c.results do
      raise unless c.results { inner }.equal?(inner)
      raise unless c.results { raise "unexpected second miss" }.equal?(inner)
      raise KeyError if aborts
      outer
    end
    raise if aborts || !value.equal?(outer)
  rescue KeyError
    raise unless aborts
  end
  expected = aborts ? inner : outer
  raise unless c.value.equal?(expected)
  raise unless c.completed == (aborts ? [inner,inner] : [inner,inner,outer])
  raise unless c.results { raise "unexpected final miss" }.equal?(expected)
end
