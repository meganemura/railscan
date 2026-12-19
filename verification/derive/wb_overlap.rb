require "json"
require "digest"

projection,two,four,out=ARGV
def pinned(path,sha)
  data=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(data)==sha
  data
end
rows=JSON.parse(pinned(projection,"02304337165654dd69f9d975c468caa7936fd4f9fa9a408ef39cb3387b2c1bf1"))
delta=JSON.parse(pinned(two,"5c3e3faf9d022e104f6421299b2db5e25dc222f313f173e3213ebccfd332d4de"))
second=delta.fetch("delta").to_h{|d|[d.fetch("key").map(&:to_s),d]}
# Withdrawn by 1522 43987f61: outer freeze does not protect host strings.
raise unless second.delete(["::EmbedProvider","false","hosts","return"])&.fetch("kind")=="gain"
fourth=pinned(four,"8a6af9da0b78d1ec7423517eed8dc1a65dbddff7b55f8f95697db9235f1d613c").lines.to_h do |l|
  o,s,n,slot,ty=l.chomp.split("\t")
  raise unless slot=="result" || slot.start_with?("param:")
  [[o,s,n,slot=="result" ? "return" : slot.delete_prefix("param:")],ty]
end
keys=rows.map{|x|JSON.parse(x.fetch("key"))}
raise unless keys.sort==fourth.keys.sort && (second.keys-keys).empty? && second.size==29
gains=rows.filter_map do |x|
  key=JSON.parse(x.fetch("key"))
  old=x.fetch("before")
  d=second[key]
  raise key.inspect if d && d.fetch("old").last!=old
  next unless old=="untyped"
  options={}
  options[2]=d.fetch("now").last if d && d.fetch("kind")=="gain"
  options[3]=x["after"] if x["status"]=="fill"
  options[4]=fourth[key] unless fourth[key]=="untyped"
  next if options.empty?
  {key:key,offers:options,disagree:options.values.uniq.size>1}
end
p gains.map{|x|x[:offers].keys}.tally
p gains.select{|x|x[:disagree]}.map{|x|x[:offers].keys}.tally
p gains.select{|x|x[:disagree] && x[:offers].key?(3)}.first(6)
File.write(out,JSON.generate(gains))
