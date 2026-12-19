require "active_support/all"
require "json"
proof=JSON.parse(File.read(ARGV.fetch(0)))
names=proof["plans"].flat_map { _1["selectors"] }.uniq.sort
raise unless names==%w[day hour month year]
cases=[nil,"UTC"].product(names).map do |zone,unit|
  Time.use_zone(zone) do
    value=1.public_send(unit)
    raise unless ActiveSupport::Duration===value
    result=value.ago
    raise unless Time===result || ActiveSupport::TimeWithZone===result
    [zone,unit,1.method(unit).owner.name,result.class.name]
  end
end
# Frozen outer dictionary does not imply frozen contents.
dict={"h"=>String.new("Hour")}.freeze
aliased=dict.fetch("h")
aliased.replace("Minute")
raise if names.include?(dict.fetch("h").downcase)
raise unless ActiveSupport::Duration===1.public_send(dict.fetch("h").downcase)
puts JSON.generate(cases)
