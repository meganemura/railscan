require "sigfactory"
require "sigfactory/scarp_project"
require "json"
root,report=ARGV
files=JSON.parse(File.read("#{root}/#{report}.json"))["files"].select{|f|f["kind"]=="ruby"}.to_h{|f|[f["path"],f]}
pjt=Sigfactory::ScarpProject.new(root)
pjt.instance_variable_set(:@files,files)
pjt.instance_variable_set(:@with_results,true)
pjt.instance_variable_set(:@trees,{})
pjt.instance_variable_set(:@templates,{})
ENV.delete("SIGFACTORY_KERNEL_RAISE")
logs={}
pjt.define_singleton_method(:partial_result?) do |body,parents,check|
  trace=[]
  result=super(body,parents,lambda do |n,bottom|
    hit=check.call(n,bottom)
    trace << [bottom ? "bot" : n.type,n.location.line,n.location.expression.source[0,90]] if hit
    hit
  end)
  if result
    loc=body.location.expression
    defn=parents[body]
    logs[[loc.source_buffer.name,defn.location.line,defn.children[defn.type==:def ? 0 : 1].to_s]]=trace
  end
  result
end
read=-> {pjt.results.map{|r|[[r.path,r.line,r.owner,r.name,r.singleton],[r.body,r.returns]]}}
held=read.call
# Counterfactual measurement only. Never write these inferred signatures.
pjt.define_singleton_method(:partial_result?){|*|false}
raw=read.call
raise unless held.map(&:first)==raw.map(&:first)
changes=held.zip(raw).filter_map do |(key,after),(_,before)|
  next if before==after
  [key,before,after,logs.fetch(key.values_at(0,1,3))]
end
File.write("#{root}/holds233.json",JSON.pretty_generate(changes))
p [held.size,changes.size,changes.map{|r|r.last.dig(0,0)}.tally]
