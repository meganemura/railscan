# Isolated controls. No application code loaded.
class Sample
  attr_accessor :label
  def set
    @label = 1
  end
end
class Required
  attr_reader :label
  def initialize(x)
    yield self if block_given?
    @label=x
  end
end
s=Sample.new
raise unless s.label.nil?
s.set
raise unless s.label==1
s.label=nil
raise unless s.label.nil?
seen=[]
r=Required.new(false){|x|seen<<x.label}
raise unless seen==[nil] && r.label.equal?(false)
raise unless Required.allocate.label.nil?
r.remove_instance_variable(:@label)
raise unless r.label.nil?
puts "unset, set, nil writer, early exposure, false, allocation, removal"
