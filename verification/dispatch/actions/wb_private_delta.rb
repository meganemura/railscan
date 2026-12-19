require "sigfactory"
require "sigfactory/scarp_project"
include Sigfactory
targets,root,report,out=ARGV
takers=JSON.parse(File.read(targets),symbolize_names:true).map do |t|
  Parameters::Method.new(**t.merge(parameters:t[:parameters].map{|p|Facts::Parameter.new(**p)}))
end
files=JSON.parse(File.read(report)).fetch("files").select{|f|f["kind"]=="ruby"}
raise unless files.all?{|f| f["status"]=="typed" && Array(f["unchecked"]).empty?}
calls=files.flat_map{|f|ScarpProject.calls_from(f)}
names=files.flat_map{|f|Parameters.names_in(f["path"],File.read(File.join(root,f["path"])))}
base,after,again=[false,true,false].map{|flag|Parameters.decide(takers,calls,names,direct_send:flag)}
raise unless base==again && base.size==after.size
delta=base.zip(after).filter_map do |x,y|
  raise unless x.with(type:y.type,reason:y.reason)==y && (!x.type || x==y)
  next if x==y
  [x.to_h,y.to_h]
end
gains=delta.select{|_,y|y[:type]}
p [files.size,base.size,base.count(&:type),after.count(&:type),delta.size,gains.size]
p gains.map{|_,y|y.values.take(4)}.first(12)
p delta.map{|_,y|y[:reason].to_s.split.take(4).join(" ")}.tally.sort_by(&:last).last(5)
File.write(out,JSON.generate({delta:,verified:false,rename:false}))
