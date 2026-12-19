# Only cache the private Parameters.decide step. The checker still sees
# every file. Never infer absence of an edge from a lost method_decls.
require "sigfactory"
require "sigfactory/scarp_project"
require "digest"
require "json"
module ParameterImpact
  P=Sigfactory::Parameters
  def self.delta(methods,old,new,stable:)
    return methods unless stable
    a=old.group_by(&:name)
    b=new.group_by(&:name)
    updated=(a.keys|b.keys).select{|key|a[key]!=b[key]}
    # Dynamic access depends even on first refusal order.
    dyn=->(calls){calls.select{|c|P::BY_NAME.include?(c.name)}}
    return methods if dyn[old]!=dyn[new]
    # initialize reads an interleaved stream of new and allocate sites.
    build=->(calls){calls.select{|c|%w[new allocate].include?(c.name)}}
    construction=build[old]!=build[new]
    methods.select do |m|
      next construction if m.name=="initialize"
      name=P.called_as(m)
      next false unless updated.include?(name)
      # In private mode only an unresolved same-name call on self can
      # open the entry. A typed call contributes through reaching only.
      pending=->(index){index.fetch(name,[]).select{|c|c.kind!="typed" && [nil,"self"].include?(c.receiver)}}
      pending[a]!=pending[b] || P.reaching(m,a)!=P.reaching(m,b)
    end
  end
  def self.calls(path)
    files=JSON.parse(File.read(path)).fetch("files").select{|f|f["kind"]=="ruby"}
    raise unless files.all?{|f|f.fetch("status")=="typed" && f.fetch("unchecked").empty?}
    [files.map{|f|f.fetch("path")},files.flat_map{|f|Sigfactory::ScarpProject.calls_from(f)}]
  end
end
if $PROGRAM_NAME==__FILE__
  include Sigfactory
  targets,root,out,*reports=ARGV
  methods=JSON.parse(File.read(targets),symbolize_names:true).map do |t|
    Parameters::Method.new(**t.merge(parameters:t[:parameters].map{|p|Facts::Parameter.new(**p)}))
  end
  files,old=ParameterImpact.calls(reports.first)
  sources=files.to_h{|f|[f,File.read(File.join(root,f))]}
  names=sources.flat_map{|f,s|Parameters.names_in(f,s)}
  decide=->(ms,cs){Parameters.decide(ms,cs,names,direct_send:true)}
  key=->(d){[d.owner,d.method,d.parameter]}
  prior=decide[methods,old]
  rows=reports.drop(1).map do |report|
    paths,current=ParameterImpact.calls(report)
    raise unless files==paths
    affected=ParameterImpact.delta(methods,old,current,stable:true)
    fresh=decide[affected,current].to_h{|d|[key[d],d]}
    incremental=prior.map{|d|fresh.fetch(key[d],d)}
    full=decide[methods,current]
    raise unless incremental==full && full.size==prior.size
    edits=full.zip(prior).reject{|a,b|a==b}
    changes=edits.map{|a,b|[key[a],b.type,a.type,a.reason]}
    p [full.size,fresh.size,changes.size,full.count(&:type)]
    prior=incremental
    old=current
    {recompute:fresh.keys,changes:}
  end
  File.write(out,JSON.generate({rows:,inputs:[targets,*reports].map{|p|Digest::SHA256.file(p).hexdigest},
    sources:sources.transform_values{|s|Digest::SHA256.hexdigest(s)},stable:["boot targets","private entry rules","source texts","unchecked set"],verified:false}))
end
