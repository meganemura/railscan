require_relative "concern_read"
dir = ARGV.fetch(0)
base = File.read("#{dir}/collections.rbs")
raise unless Digest::SHA256.hexdigest(base) == "813e1a7d8180cc7f23c466f5774b0e3bd70a067f997c5c35a0f213cb6b1b725d"
rows = JSON.load_file("#{dir}/many_graph.json")
raise unless rows.size == 26
prior = JSON.load_file("#{dir}/many_proxy.json")
raise unless rows.map { |f| f.slice(*prior.first.keys) } == prior
expected = rows.flat_map do |f|
  t = "::Array[::#{f.fetch('target')}]"
  types = ["(#{t}) -> #{t}?", "() -> ::Array[::Integer?]", "(::Array[::Integer]) -> #{t}?"]
  f.fetch("names").drop(1).zip(types).map do |name,ty|
    ["::#{f.fetch('owner')}",name,:instance,[ty]]
  end
end
shells = rows.map { |f| f.fetch("target") }.uniq.sort.map { |t| "class ::#{t}\nend\n" }.join
path = "#{dir}/graph.rbs"
File.write(path,base + shells + File.read("#{dir}/many_graph.rbs"))
all = decode(File.read(path))
raise unless all == decode(base) + expected
dup = all.group_by { |row| row.take(3) }.select { |_,ms| ms.size > 1 }
raise dup.inspect unless dup.empty?
p all.size
