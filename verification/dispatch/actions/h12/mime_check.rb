require "json"
require "digest"
manifest,report=ARGV
d=JSON.parse(File.read(manifest))
files=JSON.parse(File.read(report)).fetch("files").select{|f|f["kind"]=="ruby"}.to_h{|f|[f["path"],f]}
counts=d.fetch("sites").map do |path,entry,offset,selector,block|
  source=File.binread(path)
  raise unless Digest::SHA256.hexdigest(source)==d["pins"].fetch(path)
  prefix=source.byteslice(0,offset)
  pos={"line"=>prefix.count("\n")+1,"column"=>prefix.lines.last.to_s.chomp.size}
  pos["column"]=0 if prefix.end_with?("\n")
  calls=files.fetch(path[%r{app/controllers/.*}]).fetch("calls").select{|c|c["start"]==pos && c["method_name"]==selector}
  raise [path,offset].inspect unless calls.one?
  c=calls.first
  [selector,c["kind"],c["return_type"]]
end
p counts.tally
p [files.size,files.values.sum{|f|f["stats"]["typed_calls"]},files.values.sum{|f|f["diagnostics"].size}]
