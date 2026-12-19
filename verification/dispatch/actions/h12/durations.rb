require "json"
out=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
rows=[]
{"numeric"=>%w[second minute hour day week fortnight],"integer"=>%w[month year]}.each do |owner,units|
  sig=File.read("tmp/pre-duration/#{owner}.rbs")
  units.each do |unit|
    [unit,unit+"s"].each do |name|
      needs=[owner,"unit:#{unit}",name,"ordinary_duration"]
      active=(held & needs).empty?
      found=sig.sub!(/^(  def #{name}: .* -> )untyped$/){active ? $1+"::ActiveSupport::Duration" : $&}
      rows<<{owner:,name:,needs:,active:} if found
    end
  end
  File.write("#{out}/sig/sigfactory/#{owner}.rbs",sig)
end
sig="class ::ActiveSupport::Duration\n"
%w[ago since from_now before after until].each do |name|
  needs=["time_current","duration:#{name}"]
  active=(held & needs).empty?
  type=active ? "(::Time | ::ActiveSupport::TimeWithZone)" : "untyped"
  sig<<"  def #{name}: () -> #{type} | (untyped) -> untyped\n"
  rows<<{owner:"Duration",name:,needs:,active:}
end
sig<<"  def to_i: () -> ::Integer\nend\n"
File.write("#{out}/sig/duration.rbs",sig)
File.write("#{out}/duration-flow.json",JSON.pretty_generate({held:,rows:,verified:false}))
sig=File.read("tmp/pre-duration/time_with_zone.rbs")
zone={}
{"present?"=>"true","httpdate"=>"::String","day"=>"::Integer","month"=>"::Integer","utc"=>"::Time","to_i"=>"::Integer","before?"=>"bool","after?"=>"bool","between?"=>"bool"}.each do |name,type|
  needs=["standard_zone","time_backed",name]
  active=(held & needs).empty?
  found=sig.sub!(/^(  def #{Regexp.escape(name)}: .* -> )untyped$/){active ? $1+type : $&}
  zone[name]={type:,needs:,active:} if found
end
File.write("#{out}/sig/sigfactory/active_support/time_with_zone.rbs",sig)
calc=File.read("tmp/pre-duration/calculations.rbs")
zone["DateAndTime::Calculations"]={needs:["time_comparison"],active:!held.include?("time_comparison")}
unless held.include?("time_comparison")
  %w[before? after?].each do |name|
    raise unless calc.sub!(/^(  def #{Regexp.escape(name)}: .* -> )untyped$/){$1+"bool"}
  end
end
File.write("#{out}/sig/sigfactory/date_and_time/calculations.rbs",calc)
File.write("#{out}/zone-flow.json",JSON.pretty_generate({zone:,held:,verified:false}))
