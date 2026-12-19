# A memo write can finish after a nested writer even on a single thread.
class MemoProbe
  def lookup
    @value=yield unless defined?(@value)
    @value
  end
  def resume
    @oauth=true if lookup{Object.new}
  end
  def valid?
    !@oauth || !lookup{nil}.nil?
  end
end
normal=MemoProbe.new
normal.resume
raise unless normal.valid?
nested=MemoProbe.new
nested.lookup do
  nested.resume
  raise unless nested.valid?
  nil
end
raise if nested.valid?
