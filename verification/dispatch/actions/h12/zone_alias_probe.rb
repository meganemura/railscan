require "active_support/all"
require "time"
zone=ActiveSupport::TimeWithZone
old=Time.zone
begin
  [nil,"UTC"].each do |setting|
    Time.zone=setting
    now=Time.current
    raise unless now.instance_of?(setting ? zone : Time)
    fn=now.method(:after?)
    p [fn.owner.name,fn.original_name]
    raise unless now.after?(1.day.ago) && now.before?(2.days.from_now)
    raise unless now.httpdate.is_a?(String)
  end
  Time.zone="UTC"
  now=Time.current
  def now.>(other) = :changed
  raise unless now.after?(1.day.ago)==true
  t=Time.now
  def t.>(other) = :changed
  raise unless t.after?(1.day.ago)==:changed
ensure
  Time.zone=old
end
