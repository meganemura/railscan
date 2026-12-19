require_relative "concern_read"
dir = ARGV.fetch(0)
base = File.read("#{dir}/related.rbs")
raise unless Digest::SHA256.hexdigest(base) == "da1891e34c933330fc6663c43a15d0b32139ae8def3e065b3800116c0ae5b5cd"
facts = JSON.load_file("#{dir}/poly.json")
raise unless facts.size == 4
expected = facts.flat_map do |f|
  n = f.fetch("name")
  [["#{n}_changed?", "bool"], ["#{n}_previously_changed?", "bool"], ["reset_#{n}", "false"]].map do |m,t|
    ["::#{f.fetch('owner')}",m,:instance,["() -> #{t}"]]
  end
end
file = "#{dir}/poly_all.rbs"
File.write(file, base + File.read("#{dir}/poly.rbs"))
actual = decode(File.read(file))
raise unless actual == decode(base) + expected && actual.map { |r| r.take(3) }.uniq.size == actual.size
p actual.size
