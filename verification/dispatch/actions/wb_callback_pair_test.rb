class TestHost
  def capture(source)
    @saved=source.values_at(:first,:second)
  end
  def count
    sink(*@saved)
  end
  def sink(a=:omitted,b=:omitted)
    [a,b].count{|v|v!=:omitted}
  end
end
a=TestHost.new
b=TestHost.new
raise unless a.count==0
saved=a.capture({})
raise unless a.count==2 && b.count==0
saved << "third"
begin
  a.count
  raise "overlong splat accepted"
rescue ArgumentError
end
c=TestHost.new
c.capture({first:"x",second:nil})
raise unless c.count==2
def bad_source = Object.new
bad=bad_source
def bad.values_at(*) = [1]
c.capture(bad)
raise unless c.count==1
puts "unset, pair, host isolation, alias growth and nonstandard selection ok"
