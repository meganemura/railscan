require_relative "concern_read"
dir = ARGV.fetch(0)
def pinned(dir,name,sha)
  raw = File.read("#{dir}/#{name}")
  raise name unless Digest::SHA256.hexdigest(raw) == sha
  raw
end
pinned(dir,"assoc_rules.json","f7e82f2cc1bea33543df170a1778a699267ae7f537dcf3d64857f80efc3cd846")
prior = JSON.parse(pinned(dir,"assoc_cuts.json","390a6719e1f7016a9ed3ef64bd35450f23ccbf82507d4fa308c763f843665f8e"))
direct = JSON.parse(pinned(dir,"many.json","a345e19a43d514884d6fbf9f165f032bd4c42502f5647cae964efc545d43f6f3"))
other = JSON.parse(pinned(dir,"many_proxy.json","ac804e35e995ed13ab0112b0e3555bb66e6188fea50307b2d217db421bb89dc4"))
all = decode(pinned(dir,"collections.rbs","813e1a7d8180cc7f23c466f5774b0e3bd70a067f997c5c35a0f213cb6b1b725d"))
prefix = decode(File.read("#{dir}/assoc_chain0.rbs"))
raise unless prefix.size == 782 && all.take(782) == prefix
sites = {}
(direct+other).each do |f|
  site = "#{f['owner']}##{f['name']}"
  raise if sites.key?(site)
  sites[site] = f.fetch("names",[f.fetch("name")]).map do |method|
    all.index { |o,n,kind,_| [o,n,kind] == ["::#{f['owner']}",method,:instance] } || raise(method)
  end
end
raise unless sites.values.flatten == (782...964).to_a
tests = prior.dup
full = sites.values.select { |xs| xs.size == 4 }
ids = full.map { |xs| xs[2] }
records = full.flat_map { |xs| xs.values_at(1,3) }
tests << [["idsClean"],ids] << [["recordsClean"],records] << [%w[idsClean recordsClean],(ids+records).sort]
sites.each do |s,xs|
  tests << [["binding:#{s}"],xs]
  next unless xs.size == 4
  tests << [["idsClean:#{s}"],[xs[2]]] << [["recordsClean:#{s}"],xs.values_at(1,3)]
end
(782...964).each { |i| tests << [["local:#{i}"],[i]] }
File.write("#{dir}/many_tests.json", JSON.generate(tests))
