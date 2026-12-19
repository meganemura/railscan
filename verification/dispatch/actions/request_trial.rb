require "action_controller"
require "json"
require "tempfile"
P=ActionController::Parameters
def domain(x)
  case x
  when nil,true,false,Integer,Float,String,P then true
  when Array then x.all? { domain(_1) }
  else false
  end
end
klass=Class.new { def x=(value); :other; end }
[1,nil,"s",false,true,1.25,{a:1},[[{a:1}]]].each do |value|
  params=P.new(JSON.parse(JSON.generate(x:value)))
  v=params[:x]
  raise unless domain(v) && (klass.new.x=v).equal?(v)
end
Tempfile.create("input") do |file|
  upload=ActionDispatch::Http::UploadedFile.new(tempfile:file,filename:"x")
  raise if domain(P.new(x:upload)[:x])
end
