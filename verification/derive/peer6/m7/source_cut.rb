require "json"
require "digest"
links,inventory,ledger,out=ARGV
def read(path,sha)
  raise path unless Digest::SHA256.file(path).hexdigest==sha
  JSON.load_file(path)
end
keys,lost=read(links,"474171ebffd3749d5483816decb1bbf5f7d84e88a8af5ffc8f0f88b2546b548c")
graph=read(inventory,"9aca1dbbf1566541806430a91ba608420a99fc470a77b125677d005e3cb60831")
rows=read(ledger,"b831ff4031ef0db369d221b00673c398f9aa9ad4439e1bd6fd2526f0858cef3b")
groups=rows.group_by{|r|[r["path"],*r["key"].take(3)]}
raise unless groups.keys.sort==keys.map(&:first).sort && graph["keys"]==keys.map(&:first)
before=keys.map{|k,_|groups.fetch(k).map{|r|%w[fill same corrected].include?(r["status"])}}
edges=graph["sites"].map{|i,j,m,*|[i,j,%w[local constant name].index(m)+1]}.uniq
indexes=keys.map(&:first).each_with_index.to_h
reports=[]
lost.each do |path,methods|
  trace=methods.map{|k|indexes.fetch(k)}
  4.times do |mode|
    back=edges.select{|i,j,m|m<=mode}.group_by{|i,j,m|j}
    trace.each{|j|back.fetch(j,[]).each{|i,*|trace<<i unless trace.include?(i)}}
    after=before.each_with_index.map{|xs,i|trace.include?(i) ? xs.map{false} : xs}
    counts=[after.flatten.count(true),after.count(&:all?),after.count{|x|x.any?&&!x.all?},after.count(&:none?)]
    reports<<{path:,mode:,trace:trace.dup,counts:}
  end
end
File.write(out,JSON.generate({before:,edges:edges.map{|i,j,m|[i,[j,m]]},reports:}))
p [edges.size,reports.size]
reports.group_by{|r|r[:path]}.each{|path,rs|p [path,rs.map{|r|r[:counts][0]}] if path.match?(/searches_helper|authentication.rb|positionable.rb|rails\/engine.rb|tag_helper.rb/)}
