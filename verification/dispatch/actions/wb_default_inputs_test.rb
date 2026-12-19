require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
data=JSON.parse(File.read(out+".json"))
raise unless data["edges"].values.sum(&:size)==6
# A supplied argument is checked separately from binding a default.
factory=->(description=nil){description || "fallback"}
raise unless factory.call=="fallback" && factory.call("ok")=="ok"
raise if String===factory.call(42)
{"factory"=>5,"invalid_client"=>1,"types"=>0,"count"=>0}.each do |mode,n|
  path=out+"-"+mode
  raise unless File.read(path+"/oauth/error.rbs").scan("?untyped description").size==n
  data["rules"].each do |file,name,old,new_type,dep|
    row=File.readlines(path+"/"+file+".rbs").find{|l|l.include?("def #{name}:")}
    raise unless row.include?(dep==mode ? old : new_type)
  end
end
