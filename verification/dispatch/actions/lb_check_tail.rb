require "json"
base,after=ARGV.map do |path|
  fs=JSON.parse(File.read(path))["files"].select{|x|x["kind"]=="ruby"}
  raise unless fs.all?{|x|x["status"]=="typed" && x["unchecked"]==[]}
  p [fs.size,fs.sum{|x|x["stats"]["typed_calls"]}]
  fs.to_h{|x|[x["path"],x["diagnostics"]]}
end
raise unless base.keys.sort==after.keys.sort
a,b=[base,after].map{|h|h.flat_map{|path,ds|ds.map{|d|[path,d]}}}
p [a.size,b.size,(a-b).size,(b-a).size]
p (b-a).map{|path,d|[path,d["code"],d["start"]]}.take(8)
