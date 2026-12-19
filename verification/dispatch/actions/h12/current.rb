require "json"
require "rbs"
root,probe,report,out=ARGV
host=JSON.parse(File.read(probe))
raise unless host["owner"]=="#<Class:Time>" && host["results"].map(&:last).uniq==%w[Time ActiveSupport::TimeWithZone]
rows=JSON.parse(File.read(report))["files"].select{|f|f["kind"]=="ruby"}.flat_map do |file|
  file["calls"].filter_map do |c|
    next unless c["method_decls"]==["::Time.current"] && c["kind"]=="typed"
    [file["path"],c["start"],c["return_type"]]
  end
end
file="sig/sigfactory/time.rbs"
sig=File.read("#{root}/#{file}")
from="def self.current: () ?{ (untyped) -> untyped } -> untyped"
raise unless sig.scan(from).one?
deps=%w[standard_clock standard_zones native_lookup no_reload]
weekday_deps=%w[zone_missing local_clock time_weekday]
unless deps.include?(ENV["HOLD"])
  sig=sig.sub(from,from.delete_suffix("untyped")+"(::Time | ::ActiveSupport::TimeWithZone)")
end
RBS::Parser.parse_signature(sig)
File.write("#{out}/#{file}.new",sig)
File.rename("#{out}/#{file}.new","#{out}/#{file}")
File.write("#{out}/clock.json",JSON.pretty_generate({host:,rows:,deps:,weekday_deps:,hold:ENV["HOLD"],verified:false}))
p rows.size
file="sig/sigfactory/active_support/time_with_zone.rbs"
sig=File.read("#{root}/#{file}")
if host.fetch("weekday").values_at(0,2,3)==["ActiveSupport::TimeWithZone",true,false] && !weekday_deps.include?(ENV["HOLD"])
  raise if sig.include?("def monday?:")
  sig=sig.sub("class ::ActiveSupport::TimeWithZone\n","class ::ActiveSupport::TimeWithZone\n  def monday?: () -> bool\n")
end
RBS::Parser.parse_signature(sig)
File.write("#{out}/#{file}.new",sig)
File.rename("#{out}/#{file}.new","#{out}/#{file}")
