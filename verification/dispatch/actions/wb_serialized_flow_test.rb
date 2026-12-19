require "json"
base,out,held=ARGV
raise unless system("diff","-qr",base,held)
def document?(x)
  case x
  when Hash then x.all?{|k,v|String===k && document?(v)}
  when Array then x.all?{|v|document?(v)}
  when String,Integer,Float,true,false,nil then true
  else false
  end
end
[{},{"k"=>[1,false,nil,{"v"=>2}]},nil,1,1.0,true,false,"a",[1,"x"]].each do |x|
  raise unless Array(x).all?{|v|document?(v)}
end
raise if document?({k:1}) || document?([Object.new])
raise unless Array({"k"=>1})==[["k",1]]
{"decoded"=>3,"parse"=>2,"coerce"=>1,"tuple"=>1}.each do |mode,n|
  root=out+"-"+mode
  data=JSON.parse(File.read(root+".json"))
  raise unless data["held"]==[mode]
  src=File.read(root+"/embed_provider.rbs")
  raise unless data["rules"].keys.count{|k|src.include?("def self.#{k}: (untyped ")}==n
end
