require_relative "parameter_boot"
include Sigfactory
file,report,root=ARGV
ms=JSON.parse(File.read(file),symbolize_names:true).map do |t|
  Parameters::Method.new(**t.merge(parameters:t[:parameters].map{|p|Facts::Parameter.new(**p)}))
end
paths,calls=ParameterImpact.calls(report)
names=paths.flat_map{|p|Parameters.names_in(p,File.read(File.join(root,p)))}
solve=->(set){Parameters.decide(set,calls,names,direct_send:true).group_by{|r|[r.owner,r.method]}}
old=solve[ms]
target=ms.find{|m|m.name=="authenticated_as" && m.owner=="::Authentication"}
raise unless target && old.fetch([target.owner,target.name]).first.type=="::Session"
cases=[nil,target.with(open:"override"),target.with(callers:target.callers+["::Other"]),target.with(parameters:[]),target.with(name:"other_private")]
cases.each do |replacement|
  updated=ms.map{|m|m==target ? replacement : m}.compact
  plan=ParameterBoot.plan(ms,updated,calls,calls,context_same:true)
  partial=old.except(*plan[:erase]).merge(solve[ParameterBoot.index(updated).values_at(*plan[:recompute])])
  raise unless partial==solve[updated] && plan[:keep].size==ms.size-1
end
raise unless ParameterBoot.plan(ms,ms,calls,calls,context_same:false)[:keep].empty?
raise unless ParameterBoot.plan(ms,ms,calls,calls,context_same: :unknown)[:keep].empty?
begin
  ParameterBoot.index(ms+[target])
  raise "accepted duplicate"
rescue RuntimeError=>e
  raise unless e.message=="ambiguous entry"
end
p [ms.size,old.values.flatten.size,cases.size]
# A metadata-only change and a separate lost declaration must both invalidate.
changed=ms.map{|m|m==target ? m.with(parameters:[]) : m}
other=calls.find{|c|c.name=="resume_session" && c.reached.include?("::Authentication#resume_session")}
raise unless other
next_calls=calls.map{|c|c==other ? c.with(kind:"error",reached:[]) : c}.reverse
mixed=ParameterBoot.plan(ms,changed,calls,next_calls,context_same:true)
raise unless mixed[:keep].empty? # reordered reflection stream
next_calls.reverse!
mixed=ParameterBoot.plan(ms,changed,calls,next_calls,context_same:true)
raise unless mixed[:keep].size==ms.size-2
now=->(set){Parameters.decide(set,next_calls,names,direct_send:true).group_by{|d|[d.owner,d.method]}}
raise unless old.except(*mixed[:erase]).merge(now[ParameterBoot.index(changed).values_at(*mixed[:recompute])])==now[changed]
p mixed[:recompute]
