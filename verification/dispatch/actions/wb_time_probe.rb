require "active_support/all"
Time.zone="UTC"
now=Time.current
raise unless (now-Time.current).to_i.is_a?(Integer)
raise unless [true,false].include?(now.future?)
raise unless now > 5.seconds.ago
def monotonic_now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
deadline=monotonic_now+5.seconds
remaining=(deadline-monotonic_now).tap { raise unless _1.positive? }
raise unless ActiveSupport::Duration===remaining
raise if BigDecimal===remaining
p [ActiveSupport.version.to_s,deadline.class,remaining.class,[remaining,2.seconds.to_f].min.class]
def bounds(start,now)
  deadline=start+5.seconds
  remaining=(deadline-now).tap { |v| raise RangeError unless v.positive? }
  [remaining,[remaining,2.seconds.to_f].min]
end
raise unless bounds(0.0,0.0).last.instance_of?(Float)
short,selected=bounds(0.0,4.0)
raise unless short.equal?(selected) && ActiveSupport::Duration===selected
raise unless ActiveSupport::Duration===bounds(0.0,3.0).last
begin
  bounds(0.0,5.0)
  raise "unexpected normal exit"
rescue RangeError
end
