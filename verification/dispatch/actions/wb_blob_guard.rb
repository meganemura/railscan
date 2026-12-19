require "json"
require "digest"
require "prism"
root,full,reader,contracts,out=ARGV
e=JSON.parse(File.read(reader+".json"))
c=JSON.parse(File.read(contracts+".json"))
raise unless e["boot"]==Digest::SHA256.file(full+"/facts.json").hexdigest
f=JSON.parse(File.read(full+"/facts.json"))
hold=e["hold"].to_a | c.fetch("hold") | ENV.fetch("HOLD","").split(",")
rows=e.fetch("rows").map do |r|
  src=File.binread(root+"/"+r["file"])
  raise unless Digest::SHA256.hexdigest(src)==f["inputs"]["files"].fetch(r["file"])
  hits=[]
  Prism.parse(src).value.breadth_first_search do |n|
    next false unless Prism::IfNode===n
    pred=n.predicate
    next false unless Prism::CallNode===pred && pred.name==:attached? && pred.receiver&.slice==r["name"]
    tail=n.statements.body.first
    raise unless Prism::CallNode===tail && tail.name==:checksum
    read=tail.receiver
    raise unless read.name==:blob && read.receiver.slice==r["name"]
    hits<<[pred.location.start_offset,read.location.start_offset,read.location.end_offset]
    false
  end
  raise unless hits.one?
  deps=r["deps"]+%w[attached? blob].flat_map{|key|c["rules"].fetch(key).last}
  stable=["same_attachment","blob_present"].map{|key|r["owner"]+"."+key}
  ty=if r["type"]!="untyped" && !deps.intersect?(hold)
    hold.intersect?(stable) ? "::ActiveStorage::Blob?" : "::ActiveStorage::Blob"
  end
  {owner:r["owner"],file:r["file"],span:hits.first,deps:,stable:,conditional:ty}
end
puts JSON.generate(rows:) unless out
File.write(out,JSON.pretty_generate({rows:,verified:false,rename:false,hold:,boot:e["boot"],pins:c["pins"],
  requires:"same proxy and attachment across reads, valid nonmissing blob; presence alone is insufficient"})) if out
