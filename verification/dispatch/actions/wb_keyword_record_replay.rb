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
require "sigfactory/keyword_record"
texts=files.to_h{|f|[f["path"],File.read(File.join(root,f["path"]))]}
packed=KeywordRecord.apply(takers,calls,texts)
edges = calls.zip(packed).filter_map do |before, after|
  next if before == after
  {path: before.path, line: before.line, name: before.name, reached: before.reached,
   keywords: before.keywords, positional: after.arguments,
   invalidators: %w[source lookup signature checker calls entry_set]}
end
p [files.size, calls.size, edges.size]
runs = [false,true].map do |direct|
  a,b,c = [calls,packed,calls].map do |input|
    Parameters.decide(takers,input,names,direct_send: direct)
  end
  raise unless a == c && a.size == b.size
  delta = a.zip(b).filter_map do |x,y|
    raise unless x.with(type:y.type,reason:y.reason)==y && (!x.type || x==y)
    [x.to_h,y.to_h] unless x==y
  end
  p [direct, a.size, a.count(&:type), b.count(&:type), delta.filter_map{|_,y|y[:method] if y[:type]}]
  {direct:, delta:}
end
File.write(out, JSON.generate({edges:,runs:,verified:false,rename:false}))
