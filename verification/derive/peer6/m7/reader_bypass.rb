# Small independent controls for constructor reachability.
class Sample
  attr_reader :label
  def initialize(ok)
    if ok
      @label="ok"
    else
      fail
    end
  end
  def explicit = @label
  def self.blank = allocate
end
class Shadow < Sample
  define_method("fail"){nil}
end
class Stops < Sample
  define_method(:fail){raise RuntimeError}
end
[Sample,Shadow,Stops].each do |klass|
  [true,false,:allocate].each do |input|
    begin
      value=input==:allocate ? klass.blank : klass.new(input)
    rescue RuntimeError
      raise unless input==false && klass!=Shadow
      puts [klass,input,"exception"].inspect
      next
    end
    expected=input==true ? "ok" : nil
    raise unless value.label==expected && value.explicit==expected
    raise if input==false && klass!=Shadow
    puts [klass,input,value.label].inspect
  end
end
