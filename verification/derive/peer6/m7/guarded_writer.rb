class Sample
  class Error; end
  attr_reader :label
  def label=(candidate)
    return Error.new unless ::String === candidate
    @label=candidate
  end
end

# Standalone control. Instantiate the result projection for String and
# Integer input without claiming those are the only accepted arguments.
def replay(xs)
  call=Sample.new
  expr=Sample.new
  old=nil
  raise unless call.label.nil? && expr.label.nil?
  xs.each do |x|
    ret=call.public_send(:label=,x)
    rhs=(expr.label=x)
    raise unless rhs.equal?(x)
    if x.is_a?(String)
      raise unless ret.equal?(x)
      old=x
    else
      raise unless ret.is_a?(Sample::Error)
    end
    raise unless call.label.equal?(old) && expr.label.equal?(old)
  end
end
values=["first",Class.new(String).new("second"),123,nil,false]
histories=(0..4).sum do |n|
  values.repeated_permutation(n){|xs|replay(xs)}
  values.size**n
end
raise unless histories==781
s=Sample.new
raise unless (s.label=123)==123 && s.label.nil?
raise unless s.public_send(:label=,123).is_a?(Sample::Error)
puts histories
class Broken < Sample
  def label=(candidate)
    @label=candidate
    super
  end
end
b=Broken.new
raise unless b.public_send(:label=,123).is_a?(Sample::Error) && b.label==123
