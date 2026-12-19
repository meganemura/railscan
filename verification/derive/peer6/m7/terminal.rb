require "digest"
require "json"
require "rbs"
def data(path,sha)
  s=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(s)==sha
  s
end
ir,tsv,lines,root=ARGV
rows=JSON.parse(data(ir,"39a568f8cc09f66d51a4abcee813806a73feb336cad2b53aa1c83788f6ae2649"))
table=data(tsv,"9ea4d88404a6c9e3fd1d2c4f255d9124dc3beaf6ab243ba14c973b59b3d3e2cd").lines
keep=JSON.parse(data(lines,"5ec95967939cd683a98df7a48ea401c4cfafa48b1a668791953d95270fe64973")).fetch("s4").fetch("candidate")
def early(n)
  %w[ret return].include?(n.fetch("op")) || n.fetch("xs").any?{|x|early(x.fetch("node"))}
end
out=keep.filter_map do |line|
  owner,side,name,slot,ty=table.fetch(line-1).chomp.split("\t")
  next unless slot=="return"
  hits=rows.select{|r|"::"+r.fetch("owner")==owner && r.fetch("singleton").to_s==side && r.fetch("name")==name}
  next unless hits.one?
  row=hits.first
  node=row.dig("ir","node")
  next unless node && node["op"]=="seq" && node["xs"].one?
  call=node["xs"].first.fetch("node")
  next unless call["op"]=="call" && !early(call)
  sha,start,stop,method,seq=call.fetch("arg").split(":")
  raise unless sha==row.fetch("sha") && seq && row["start"]<=Integer(start) && Integer(stop)<=row["stop"]
  data(File.join(root,row["file"]),sha)
  raise unless RBS::Parser.parse_type(ty).to_s==ty
  {line:line,ty:ty,method:method,key:call["arg"],ir:row["ir"],file:row["file"],span:row.values_at("start","stop")}
end
raise unless out.size==79
puts JSON.generate(out)
