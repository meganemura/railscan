require_relative "mint_replay"
require "open3"
file=File.expand_path("../../../../lib/sigfactory/results.rb",__dir__)
pin(file,"68169e76aeded4ffc2c28c99b1585899b4f44a2e8656e4c96fa301696c2274a0")
require file
table,out=ARGV
def arms(type)
  if RBS::Types::Union===type
    type.types.flat_map{|t|arms(t)}
  else
    [type.to_s]
  end
end
def parse(t)
  RBS::Parser.parse_type(t,require_eof:true)
end
def replay(values)
  emitted=Sigfactory::Results.union(values)
  {inputs:values.flat_map{|v|arms(parse(v))},output:arms(parse(emitted)),emitted:emitted}
end
rows=pin(table,"37a436cd64d45d9246090eecae9831bca9f186ad2e6522f30cf563bdbd7516b7").lines
samples=rows.each_with_index.filter_map do |l,i|
  t=l.chomp.split("\t").last
  next if i==0 || t.include?("untyped")
  # Reconstructed replays, not observations of the original Steep exit list.
  replay([t]).merge(slot:i+1)
end
raise unless samples.size==497
controls=[replay(['::Integer','nil','::String','::Integer']),replay(['"a|b"','::Symbol']),
          replay(['"<%secret%>"','nil']),{inputs:['nil','::String'],output:['::String']},
          {inputs:[],output:['nil']}]
Dir.mkdir(out)
File.write("#{out}/proof.json",JSON.pretty_generate(samples+controls))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"Layers.lean"),"#{out}/proof.json")
raise log unless status.success? && !log.include?("sorryAx")
results=JSON.parse(log.lines.last)
raise unless results.size==samples.size+controls.size && results.last(5)==[true,true,false,false,false]
p samples.zip(results).reject(&:last).map{|r,_|r[:slot]}
p [samples.size,results.take(samples.size).count(true),controls[2]]

# Research-only recovery: use parsed arms, never rewrite inside an RBS token.
# Unreadable checker-specific constructs require their own witness.
def literal_union(values)
  names=values.flat_map{|v|arms(parse(v))}.uniq.sort_by{|x|[x=="nil" ? 1 : 0,x]}
  emitted=names.map{|n|"(#{n})"}.join(" | ")
  {inputs:names,output:arms(parse(emitted)),emitted:emitted}
end
r=Sigfactory::Results
m=r::Method.new(owner:"::Parcel",name:"label",singleton:false,overloaded:false,declared:false,family:[],library:nil)
result=r::Result.new(path:"p.rb",line:1,owner:"::Parcel",name:"label",singleton:false,
  body:'"<%secret%>"',body_text:nil,returns:["nil"])
raise unless r.verdict(m,[result],Set.new)==['"bool" | nil',nil]
fixed=literal_union([result.body,*result.returns])
raise unless fixed[:output]==['"<%secret%>"','nil']
File.write("#{out}/recovered.json",JSON.generate([fixed]))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"Layers.lean"),"#{out}/recovered.json")
raise log unless status.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]
p fixed
