require "json"
proof,*files=ARGV
doc=JSON.parse(File.read(proof))
raise unless doc.fetch("held")=={"::ActiveStorage::Sluggable"=>"namespace not in boot"}
raise unless files.size==4
files.each_slice(2).with_index do |(report,delta),i|
  rows=JSON.parse(File.read(report)).fetch("files")
  d=JSON.parse(File.read(delta))
  raise unless d.except("gains").values.all?(&:empty?)
  expected=doc.fetch("sites").map do |owner,r|
    f=rows.find{|file|file["path"]==r["path"]}
    key=[r["start"],r[i.zero? ? "header" : "finish"],"included"]
    hits=f.fetch("calls").select{|c|c.values_at("start","end","method_name")==key}
    raise owner unless hits.one? && hits.first.values_at("kind","method_decls","return_type")==["typed",[owner+".included"],"(::Proc | nil)"]
    [r["path"],*key]
  end
  raise unless expected.tally==d.fetch("gains").tally
  held=rows.flat_map{|f|f["calls"].to_a.select{|c|c["method_decls"]==["::ActiveStorage::Sluggable.included"]}}
  raise unless held.one? && held.first["return_type"]=="untyped"
end
