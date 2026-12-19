require "json"
require "digest"
require "rbs"
ledger,projected,overlay,out=ARGV
data=JSON.parse(File.read(ledger))
report=JSON.parse(File.read(projected))
sha=->(p) { Digest::SHA256.file(p).hexdigest }
raise unless sha.call(ledger)==report["hashes"].last && data["boot"]==report["hashes"][1]
manifest=Dir.glob("**/*.rbs",base:overlay).sort.to_h { [_1,sha.call("#{overlay}/#{_1}")] }
raise unless manifest==data["stages"].last["manifest"]
records=data.fetch("records")
rows=report.fetch("rows")
by_slot=rows.to_h { |r| [[*r["key"],r["slot"]],r] }
raise unless by_slot.size==rows.size
types=records.flat_map do |r|
  path,source,byte,owner,name=r.fetch("key")
  singleton=r["kind"]=="singleton"
  r.fetch("slots").filter_map do |s|
    old=by_slot.delete([owner,singleton,name,s["slot"]])
    raise unless old && old.values_at("original","type","parameter","state")==s.values_at("original","type","parameter","state")
    next unless s["state"]=="conditional"
    raise unless manifest.value?(r["signature"])
    [owner,singleton,name,s["slot"],s["parameter"],s["type"],s["original"],old["status"],path,byte,s["events"].last["label"]]
  end
end
raise unless by_slot.empty?
sources=records.map { _1["key"].take(2) }.uniq
raise unless sources.to_h.size==sources.size
File.write(out,JSON.generate({verified:false,boot:data["boot"],hashes:report["hashes"],sources:sources.to_h,
  assumptions:data["stages"].to_h { [_1["label"],_1["assumptions"]] },
  columns:%w[owner singleton method slot parameter type original frozen_status path name_byte stage],rows:types})+"\n")
p types.map { _1[7] }.tally
