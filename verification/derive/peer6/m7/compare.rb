require "json"
require "digest"
def load_pinned(path,sha)
  data=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(data)==sha
  JSON.parse(data)
end
old,updated,table,simple=ARGV
a=load_pinned(old,"459a13d77247182d9f2494e44fb802c5d3e85711f747334c89dee921d3f34d4c")
b=load_pinned(updated,"39a568f8cc09f66d51a4abcee813806a73feb336cad2b53aa1c83788f6ae2649")
certs=load_pinned(simple,"a6451a33e2a3612da62c5a1926e103ac2c1a7ffe0890871f963eaa05c660c4fc")
raise unless Digest::SHA256.file(table).hexdigest=="9ea4d88404a6c9e3fd1d2c4f255d9124dc3beaf6ab243ba14c973b59b3d3e2cd"
tsv=File.readlines(table)
first=[99,259,698,725,805,1222,1255,1278]
(first+[20,352,354,479,577,844,849,877,927,586,18,140,147,1032]).sort.each do |line|
  owner,side,name,slot=tsv.fetch(line-1).split("\t")
  raise unless side=="false" && slot=="return"
  x,y=[a,b].map do |rows|
    hits=rows.select{|r|!r.fetch("singleton") && "::"+r.fetch("owner")==owner && r.fetch("name")==name}
    raise unless hits.one?
    hits.first
  end
  keys=%w[file sha start stop params ir]
  raise line.to_s unless x.fetch("ir") && x.fetch_values(*keys)==y.fetch_values(*keys)
  if first.include?(line)
    entries=certs.select{|c|JSON.parse(c["id"]).first==[owner,"instance",name]}
    raise unless entries.one? && entries.first["ir"]==y["ir"]
  end
  puts line
end
