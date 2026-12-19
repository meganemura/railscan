require "active_support"
require "active_support/time"
class Availability
  attr_accessor :is_unavailable
  def unavailable_at=(value)
    :ignored
  end
  def is_unavailable=(what)
    self.unavailable_at = ((what.to_i == 1 && !is_unavailable) ? Time.current : nil)
  end
end
a=Availability.new
[ nil, "Asia/Tokyo" ].each do |zone|
  Time.use_zone(zone) do
    result=a.public_send(:is_unavailable=,1)
    raise unless result.class==(zone ? ActiveSupport::TimeWithZone : Time)
    raise unless a.public_send(:is_unavailable=,0).nil?
    raise unless (a.is_unavailable=1)==1
    p result.class
  end
end
