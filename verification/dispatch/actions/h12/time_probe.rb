require "active_record"
require "active_support/time"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:moments){|t|t.datetime :stamp}
class Moment < ActiveRecord::Base
  self.time_zone_aware_attributes=true
end
["UTC","Asia/Tokyo"].each do |zone|
  Time.use_zone(zone) do
    ["2026-01-01 12:00",Time.zone.now,DateTime.now,Date.today,42,nil].each do |input|
      e=Moment.new(stamp:input)
      result=e.stamp_for_database
      expected=case input
      when Integer then Integer
      when nil then NilClass
      else zone=="UTC" ? ActiveSupport::TimeWithZone : Time
      end
      raise unless result.instance_of?(expected)
    end
  end
end
