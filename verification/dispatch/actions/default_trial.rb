require "bigdecimal"
require_relative "forward_exit"
root,evidence=ARGV
row=JSON.parse(File.read(evidence)).fetch("row")
source=File.binread("#{root}/#{row["path"]}")
raise unless Digest::SHA256.hexdigest(source)==row["sha"]
fn=all(Prism.parse(source).value,Prism::DefNode).find { _1.name_loc.start_offset==row["byte"] }
sends=all(fn,Prism::CallNode).select { _1.slice=="10 + logo_width + logo_padding" }
raise unless sends.size==2
def measure(logo_width:0,logo_padding:0)
  first=10+logo_width
  [first.class,(first+logo_padding).class]
end
raise unless measure==[Integer,Integer]
raise unless measure(logo_width:BigDecimal("0"))==[BigDecimal,BigDecimal]
raise unless measure(logo_padding:BigDecimal("0"))==[Integer,BigDecimal]
p [sends.map { _1.location.start_line },measure]
