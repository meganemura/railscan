require_relative "wb_union"
require "digest"
def read_slots(path)
  rows=File.readlines(path,chomp:true).to_h do |line|
    o,s,m,k,t=line.split("\t",5)
    [[o,s,m,k=="result" ? "return" : k.delete_prefix("param:")],t]
  end
  raise unless rows.size==943
  rows
end
old,peer,out,*steps=ARGV
boot,header,*lines=File.readlines(old,chomp:true)
peer_boot,_,*peers=File.readlines(peer,chomp:true)
raise unless boot==peer_boot
links=peers.to_h{|l|x=l.split("\t",-1);[x.take(4),x]}
base=read_slots("tmp/proj1729/base.tsv")
previous=read_slots("tmp/proj1729/wb1726.tsv")
pins=lines.to_h{|l|x=l.split("\t",-1);raise unless previous.fetch(x.take(4))==x[6];[x.take(4),x[5]]}
steps.each do |stage|
  path="tmp/proj#{stage}/sigfactory.tsv"
  current=read_slots(path)
  premise="S#{stage}-"+Digest::SHA256.file(path).hexdigest[0,16]
  current.each{|k,v|pins[k]=premise if previous.fetch(k)!=v}
  previous=current
end
counts=Hash.new(0)
File.open(out,"w") do |io|
  io.puts boot,header
  previous.sort.each do |k,v|
    next if v=="untyped" || base.fetch(k)==v
    kind=base[k]=="untyped" ? "gain" : "changed"
    ref=links[k]
    match=ref ? WBUnion.compare(v,ref.fetch(6)) : "not_in_peer_delta"
    counts[[kind,match]]+=1
    id="D"+Digest::SHA256.hexdigest(([boot.split("\t").last]+k).join("\t"))[0,12]
    io.puts [*k,id,pins.fetch(k),v,kind,ref&.fetch(4),match].join("\t")
  end
end
p counts
