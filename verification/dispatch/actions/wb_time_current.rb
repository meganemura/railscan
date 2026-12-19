require "digest"
require "json"
require "rbs"
base,dir,out=ARGV
pins={"calculations"=>"02ebd2d3e2dfe19c0850f96ede08a7e8f0dc4bd98562d1fbc54e74d854fb1eeb",
      "time_zone"=>"af2c043685c1c7adabbc894b864114635655699d63d4cdfb44608d47b576d887"}
pins.each{|name,h|raise unless Digest::SHA256.file(dir+"/"+name+".rb").hexdigest==h}
s=File.read(base+"/time.rbs")
raise unless Digest::SHA256.hexdigest(s)=="e16158cc1eaa429ce8bd364e75e346327325cff0c1bff3896c04236858d52534"
hold=ENV.fetch("HOLD","").split(",")
arms={"zone"=>["::ActiveSupport::TimeWithZone",%w[current_lookup zone_reader zone_now conversion]],
      "fallback"=>["::Time",%w[current_lookup zone_reader time_now]]}
supported=arms.reject{|_,(_,deps)|hold.intersect?(deps)}
if supported.size==arms.size
  head="  def self.current: () ?{ (untyped) -> untyped } -> "
  raise unless s.sub!(head+"untyped",head+"("+supported.values.map(&:first).join(" | ")+")")
end
RBS::Parser.parse_signature(s)
Dir.mkdir(out)
File.write(out+"/time.rbs",s)
File.write(out+".json",JSON.pretty_generate({pins:,arms:,supported:,hold:,verified:false,rename:false,
  requires:"standard clock lookup, zone reads return nil or a standard zone, ordinary conversion; no fixed zone assumed"}))
