require "active_support/all"
Time.zone_default=nil
Time.zone=nil
raise unless Time.current.instance_of?(Time)
Time.use_zone("UTC") do
  raise unless Time.current.instance_of?(ActiveSupport::TimeWithZone)
end
raise unless Time.current.instance_of?(Time)
# Reader may be invoked twice. A changed zone can remove normal exit.
class << Time
  def zone
    @calls=(@calls || 0)+1
    @calls==1 ? ActiveSupport::TimeZone["UTC"] : nil
  end
end
begin
  Time.current
  raise "expected failed second lookup"
rescue NoMethodError => error
  raise unless error.name==:now && error.receiver.nil?
end
puts "two normal clock branches and a disappearing zone checked"
