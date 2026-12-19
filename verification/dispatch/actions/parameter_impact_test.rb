require_relative "parameter_impact"
include Sigfactory
target=->(name){Parameters::Method.new(owner:"::C",name:name,parameters:[Facts::Parameter.new(kind:"req",name:"x")],callers:["::C"],open:nil)}
pack=target["pack"]
other=target["other"]
build=target["initialize"]
methods=[pack,other,build]
call=Parameters::Call.new(path:"x",line:1,name:"pack",kind:"typed",receiver:nil,receiver_type:nil,reached:["::C#pack"],arguments:[["int","::Integer"]],keywords:{},spread:nil)
base=[call,call.with(name:"other",reached:["::C#other"]),call.with(name:"new",receiver:"const",receiver_type:"singleton(::C)",reached:["::C.new"])]
actual=->(xs,ys){ParameterImpact.delta(methods,xs,ys,stable:true)}
raise unless actual[base,base].empty?
raise unless actual[base,base.drop(1)]==[pack]
raise unless actual[base,base+[call.with(kind:"error",reached:[])]]==[pack]
raise unless actual[base,base+[call.with(name:"allocate")]]==[build]
raise unless ParameterImpact.delta(methods,base,base,stable:false)==methods
x=call.with(name:"send",line:5,receiver:"lvar",receiver_type:"untyped")
y=x.with(name:"method",line:7)
raise unless actual[[x,y],[y,x]]==methods
# Cross-selector reorder changes first refusal even when per-name bags agree.
decide=->(calls){Parameters.decide(methods,calls,[],direct_send:true)}
raise if decide[base+[x,y]]==decide[base+[y,x]]
inputs=[*base,x,y,call.with(name:"allocate",kind:"error",reached:[])]
rng=Random.new(2241)
500.times do
  before=inputs.sample(rng.rand(7),random:rng)
  after=inputs.sample(rng.rand(7),random:rng)
  affected=actual[before,after].map(&:name)
  decide[before].zip(decide[after]).each{|a,b|raise unless a==b || affected.include?(a.method)}
end
puts "ok"
