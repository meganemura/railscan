require "json"
require "digest"
require "rbs"
def read(file,sha)
  data=File.binread(file)
  raise file unless Digest::SHA256.hexdigest(data)==sha
  data
end
ir,tsv,lines=ARGV
rows=JSON.parse(read(ir,"39a568f8cc09f66d51a4abcee813806a73feb336cad2b53aa1c83788f6ae2649"))
table=read(tsv,"9ea4d88404a6c9e3fd1d2c4f255d9124dc3beaf6ab243ba14c973b59b3d3e2cd").lines
keep=JSON.parse(read(lines,"5ec95967939cd683a98df7a48ea401c4cfafa48b1a668791953d95270fe64973")).fetch("s4").fetch("candidate")
data=keep.filter_map do |line|
  o,s,n,slot,ty=table.fetch(line-1).chomp.split("\t")
  next unless slot=="return" && (ARGV[3]=="all" || RBS::Parser.parse_type(ty).to_s=="::String")
  hits=rows.select{|r|"::"+r["owner"]==o && r["singleton"].to_s==s && r["name"]==n}
  next unless hits.one? && hits.first["ir"]
  {line:line,expr:hits.first.fetch("ir"),ty:ty}
end
puts JSON.generate(data)
