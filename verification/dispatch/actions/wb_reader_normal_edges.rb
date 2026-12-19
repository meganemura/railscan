require "json"
require "digest"
ledger,*paths,out=ARGV
raise unless paths.size==4
meta=JSON.parse(File.read(ledger))
raise unless meta.fetch("hold").empty? && meta.fetch("sha")=="feadba67d907dccf426b1fdf35558d7ac28561a7acdcd256f353f277b4ff5d88"
files=paths.map{|path|JSON.parse(File.read(path)).fetch("files")}
deps=meta.fetch("dependencies").fetch("leaf")
hold=ENV.fetch("HOLD","").split(",")
raise unless (hold-deps).empty?
rows=[["book",19,47,"markable"],["leaf",22,51,"fingerprintable_content"],["leaf/editable",37,17,"update!"]].map do |stem,line,col,name|
  path="app/models/"+stem+".rb"
  spans=files.map do |fs|
    f=fs.find{|x|x["path"]==path}
    raise unless f["status"]=="typed"
    calls=f.fetch("calls").select{|c|c["start"]["line"]==line && c["method_name"]==name}
    raise unless calls.one?
    call=calls.first
    [call,f.fetch("diagnostics").select{|d|d["start"]=={"line"=>line,"column"=>col}}.map{|d|d["code"]}]
  end
  raise unless spans.map{|c,_|c.values_at("start","end")}.uniq.one?
  raise unless spans.take(2).all?{|_,errors|errors.include?("Ruby::NoMethod")}
  targets=%w[Page Picture Section].map{|t|"::#{t}##{name}"}
  raise unless spans.last(2).all?{|c,errors|errors.empty? && c["kind"]=="typed" && c["method_decls"]==targets}
  returns=spans.last(2).map{|c,_|c["return_type"]}.uniq
  raise unless returns.one? && returns.first!="untyped"
  {path:path,span:spans.first.first.values_at("start","end"),name:name,targets:targets,
   normal:(returns.first if hold.empty?),exception:"nil receiver: NoMethodError after argument evaluation",
   diagnostic:"Ruby::NoMethod retained",requires:deps,missing:hold}
end
p rows.map{|r|r[:normal]}
File.write(out,JSON.pretty_generate({pins:([ledger]+paths).map{|f|Digest::SHA256.file(f).hexdigest},
  rows:rows,assumes:meta["assumes"]+["standard nil dispatch","non-nil control used only for this receiver"],
  verified:false,rename:false}))
