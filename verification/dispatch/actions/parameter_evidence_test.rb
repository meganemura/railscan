require_relative "parameter_evidence"
include Sigfactory
def snapshot(root,targets,report)
  methods=JSON.parse(File.read(targets),symbolize_names:true).map{|t|Parameters::Method.new(**t.merge(parameters:t[:parameters].map{|p|Facts::Parameter.new(**p)}))}
  files,calls=ParameterImpact.calls(report)
  raise if files.empty? || files.uniq!=files
  names=files.flat_map{|f|Parameters.names_in(f,File.read(File.join(root,f)))}
  [methods,calls,names,{},true]
end
dir=ARGV.first
a,b=%w[K0ZzYL IqgMhO].map{|id|s="#{dir}/#{id}";snapshot(s,s+"/targets.json",s+"/report.json")}
p ParameterEvidence.check(a,b)
p ParameterEvidence.check(b,a)
m,c,n,u,d=a
extra=Parameters.names_in("extra.rb","class Checkout; def run(x); send(x); end;end")
p ParameterEvidence.check(a,[m,c,n+extra,u,d])
p ParameterEvidence.check(a,[m,c,n,{"new"=>"unread.rb"},d])
p ParameterEvidence.check(a,[m,c.reverse,n.reverse,u,d])
raise unless ParameterEvidence.check(a,b).fetch(:dirty).empty?
raise unless ParameterEvidence.check(a,[m,c,n+extra,u,d]).fetch(:changed)==[["::Checkout","initialize"]]
random=Random.new(2243)
100.times do
  cs=c.shuffle(random:random).take(random.rand(c.size+1))
  ns=(n+extra).shuffle(random:random).take(random.rand(n.size+1))
  ParameterEvidence.check(a,[m,cs,ns,{"new"=>"unread.rb"},random.rand(2).zero?])
end
wb=File.dirname(dir)
x=snapshot(wb+"/check1764",wb+"/private2200.json",wb+"/chain2213/3.check/scarp.json")
m,c,n,u,d=x
tests=[["reverse",c.reverse,n,d],["off",c,n,false],["reverse_names",c,n.reverse,d]]
tests.each do |kind,cs,ns,flag|
  result=ParameterEvidence.check(x,[m,cs,ns,u,flag])
  p [kind,m.size,result[:dirty].size,result[:changed].size,result[:count]]
end
