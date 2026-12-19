require "digest"
require "rbs"
require "json"
# Frozen original A only. The staged table has return slots, not full overloads.
def read(path,sha)
  data=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(data)==sha
  data
end
tsv,lines,certs=ARGV
table=read(tsv,"9ea4d88404a6c9e3fd1d2c4f255d9124dc3beaf6ab243ba14c973b59b3d3e2cd").lines.map{|l|l.chomp.split("\t")}
keep=JSON.parse(read(lines,"5ec95967939cd683a98df7a48ea401c4cfafa48b1a668791953d95270fe64973")).fetch("s4").fetch("candidate")
rows=JSON.parse(read(certs,"a6451a33e2a3612da62c5a1926e103ac2c1a7ffe0890871f963eaa05c660c4fc"))
raise unless rows.size==18 && keep.size==359
joined=rows.filter_map do |c|
  owner,side,name=JSON.parse(c.fetch("id")).first
  raise unless side=="instance"
  indices=table.each_index.select{|i|table[i].first(4)==[owner,"false",name,"return"]}
  raise unless indices.one?
  i=indices.first
  next unless keep.include?(i+1)
  ty=table[i].fetch(4)
  sig=RBS::Parser.parse_method_type(c.fetch("signature"))
  raise unless sig.type.return_type.to_s==RBS::Parser.parse_type(ty).to_s
  {line:i+1,cert:c,ty:ty}
end
puts JSON.generate(joined.sort_by{_1[:line]})
