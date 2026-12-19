require "json"
# Each row isolates the direct typed call and a single reflective edge.
before,initial,corrected=ARGV.map{|f|JSON.parse(File.read(f))}
[[before,[5,6,8,10]],[initial,[8,10]],[corrected,[8]]].each do |pair,expected|
  raise unless pair.size==2
  pair.each do |rows|
    raise unless rows.map(&:first)==[5,6,7,8,9,10,13]
    raise unless rows.filter_map{|l,_,d|l if d["type"]=="::Integer"}==expected
    raise unless rows.all?{|l,_,d|expected.include?(l) || d["type"].nil?}
  end
end
puts "both engines: 3 false entries, then 1, then 0; one ordinary send retained"
