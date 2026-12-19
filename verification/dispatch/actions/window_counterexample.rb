# Isolated counterexamples to unconditional constructor/alias coverage.
class SampleWindow
  attr_reader :size
  alias_method :length, :size
  def initialize(size)
    @size=size
  end
end

def emit_window(rows)
  first=rows.first
  size=first ? first.thread_size : 0
  yield SampleWindow.new(size)
end

Row=Struct.new(:thread_size)
emit_window([]) { raise unless _1.length==0 }
emit_window([Row.new(4)]) { raise unless _1.length==4 }
emit_window([Row.new(nil)]) { raise unless _1.length.nil? }
raise unless SampleWindow.new("external").size=="external"
window=SampleWindow.new(3)
class SampleWindow
  def size = "redefined"
end
raise unless window.length==3 && window.size=="redefined"
puts "empty and projected rows, nullable replacement, external constructor and alias snapshot checked"
