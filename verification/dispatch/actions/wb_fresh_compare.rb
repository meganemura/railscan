require "json"
out,ledger,*files=ARGV
raise unless files.size==6
meta=JSON.parse(File.read(ledger))
raise unless meta["active"]
file,line,name,decl,old=meta.fetch("original")
key=[file,*meta.fetch("site"),name]
results=files.each_slice(3).map do |base,trial,delta|
  d=JSON.parse(File.read(delta))
  raise unless %w[added missing gains held errors_added errors_removed].all?{|k|d.fetch(k).empty?}
  raise unless d.fetch("drift").size==1 && d["drift"].first.first==key
  a,b=[base,trial].map{|p|JSON.parse(File.read(p))}
  original=a["files"].find{|f|f["path"]==file}
  target=b["files"].find{|f|f["path"]==file}
  pick=->(f){f["calls"].select{|r|r.values_at("start","end","method_name")==key.drop(1)}}
  x,y=[original,target].map{|f|arr=pick.call(f);raise unless arr.one?;arr.first}
  raise unless x.values_at("kind","method_decls","return_type")==["typed",[decl],old]
  raise unless y.values_at("kind","method_decls","return_type")==["typed",[meta["projection"]],"::String"]
  raise unless target["calls"].any?{|r|r["start"]["line"]==84 && r["method_name"]==name && r["return_type"]=="untyped"}
  raise unless x["receiver_type"]=="::Oauth::RefreshToken" && y["receiver_type"]=="(::Oauth::RefreshToken & ::_FreshReader)"
  [x,y].each{|r|raise if r.key?("receiver") && r["receiver"]!={"node"=>"lvar","type"=>r["receiver_type"]}}
  delta_keys=(x.keys|y.keys).select{|k|x[k]!=y[k]}
  raise delta_keys.inspect unless (delta_keys-%w[return_type receiver_type receiver method_decls]).empty?
  row=[key,decl,y["method_decls"],y["return_type"]]
  y.replace(x)
  [[55,"id"],[63,"destroy"]].each do |line,meth|
    r=target["calls"].find{|c|c["start"]["line"]==line && c["method_name"]==meth}
    raise unless r["receiver_type"]=="(::Oauth::RefreshToken & ::_FreshReader)"
    if r["receiver"]
      raise unless r["receiver"]=={"node"=>"lvar","type"=>r["receiver_type"]}
      r["receiver"]["type"]="::Oauth::RefreshToken"
    end
    r["receiver_type"]="::Oauth::RefreshToken"
  end
  sink=target["calls"].find{|c|c["start"]["line"]==56 && c["method_name"]=="encrypt_and_sign"}
  if sink.key?("arguments")
    raise unless sink["arguments"]==[{"node"=>"send","type"=>"::String"}]
    sink["arguments"].first["type"]="untyped"
  end
  raise unless a==b
  row
end
raise unless results.first==results.last
File.write(out,JSON.pretty_generate({row:results.first,conditional:true,verified:false,rename:false}))
