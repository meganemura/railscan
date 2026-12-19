# Emit kernel checks over the event relation. This does not certify the Ruby frontend.
require "json"
puts "import Setup", "open Yield.Setup"
count = 0
ARGF.each_line do |line|
  row = JSON.parse(line)
  row.fetch("paths").each do |path|
    next if path["gap"]
    rs = []
    path.fetch("events").each_with_index do |e, i|
      case e.first
      when "write" then rs << "(#{i},[])"
      when "yield" then rs << "(#{i},[#{Integer(e.last)}])"
      end
    end
    proof = path.fetch("ranks").map { |x,r| "(#{Integer(x)},#{Integer(r)})" }
    puts "example : Flow.check [#{rs.join(',')}] [#{proof.join(',')}] = true := by decide +kernel"
    count += 1
  end
end
warn "rank checks #{count}"
