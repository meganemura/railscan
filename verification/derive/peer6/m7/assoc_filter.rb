require_relative "concern_read"
dir = ARGV.fetch(0)
raw = File.read("#{dir}/assoc_chain0.rbs")
manifest = JSON.load_file("#{dir}/assoc_manifest.json")
raise unless Digest::SHA256.hexdigest(raw) == manifest.fetch("file")
all = decode(raw)
raise unless JSON.parse(JSON.generate(all)) == manifest.fetch("manifest").map { |m| m.fetch("member") }
members = RBS::Parser.parse_signature(raw).last.flat_map(&:members)
raise unless members.size == all.size
JSON.load_file("#{dir}/assoc_lost.json").each_with_index do |lost,idx|
  lines = raw.lines
  lost.each do |i|
    loc = members.fetch(i).location
    (loc.start_line..loc.end_line).each { |n| lines[n-1] = "" }
  end
  file = "#{dir}/revoked#{idx}.rbs"
  File.write(file,lines.join)
  expected = all.each_index.reject { |i| lost.include?(i) }.map { |i| all[i] }
  raise idx.inspect unless decode(File.read(file)) == expected
end
