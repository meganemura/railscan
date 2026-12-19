require "digest"
require "sigfactory"
require "sigfactory/scarp_project"
require "json"
include Sigfactory
targets,root,input,capture,out=ARGV
methods=JSON.parse(File.read(targets),symbolize_names:true).map do |t|
  Parameters::Method.new(**t.merge(parameters:t[:parameters].map{|p|Facts::Parameter.new(**p)}))
end
proof=JSON.parse(File.read(capture+".proof"))
raise unless Digest::SHA256.file(input).hexdigest==proof["input"]
names=proof["sources"].flat_map do |path,sha|
  source=File.read(File.join(root,path))
  raise unless Digest::SHA256.hexdigest(source)==sha
  Parameters.names_in(path,source)
end
raise unless (proof["bindings"].values-names.select{|n|n.path==proof["path"] && n.how=="symbol"}.map(&:name)).empty?
runs=[input,capture].flat_map do |f|
  calls=JSON.parse(File.read(f))["files"].select{|r|r["kind"]=="ruby"}.flat_map{|r|ScarpProject.calls_from(r)}
  [false,true].map{|flag|Parameters.decide(methods,calls,names,direct_send:flag)}
end
raise unless runs.all?{|r|r.size==74}
p runs.map{|r|r.count(&:type)}
raise unless runs[0]==runs[2] && runs[1]==runs[3] unless proof["lost"].empty?
runs[2].zip(runs[1]).each{|a,b|p [a.to_h,b.type] if a.type && a.type!=b.type}
File.write(out,JSON.generate(runs.map{|r|r.map(&:to_h)}))
