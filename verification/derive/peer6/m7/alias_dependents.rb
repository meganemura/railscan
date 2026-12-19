require_relative "forward_catalog"
require "prism"
app,final,cut,out=ARGV
decls=JSON.load_file("#{final}/certificate.json").first.map{|x|x.fetch("key")}
raise unless decls.uniq.size==613
lost=JSON.parse(pin(cut,"a41324a030f1281f64a1494d1f113719080cb215bd956b1b38685cd9906fad80")).values.flatten
ids=decls.each_with_index.to_h
sources={}
edges=[]
scanned=[]
lost.map{|key|JSON.parse(key).first}.uniq.each do |file|
  path="app/models/"+file.delete_suffix(".rbs")+".rb"
  src=File.binread("#{app}/#{path}")
  sources[path]=Digest::SHA256.hexdigest(src)
  tree=Prism.parse(src)
  raise unless tree.success?
  klass=tree.value.statements.body.grep(Prism::ClassNode).fetch(0)
  owner="::"+klass.constant_path.slice
  methods=klass.body.body.grep(Prism::DefNode).map{|m|[m,!!m.receiver]}
  klass.body.body.grep(Prism::SingletonClassNode).each do |cl|
    raise unless Prism::SelfNode===cl.expression
    methods.concat(cl.body.body.grep(Prism::DefNode).map{|m|[m,true]})
  end
  methods.each do |m,singleton|
    key=lambda{|name|JSON.generate([file,owner,singleton.to_s,name.to_s])}
    caller=ids[key.call(m.name)]
    next unless caller
    scanned<<caller
    ns=[m]
    ns.each{|n|ns.concat(n.compact_child_nodes)}
    ns.grep(Prism::CallNode).each do |c|
      next if c.receiver && !(Prism::SelfNode===c.receiver)
      callee=ids[key.call(c.name)]
      edges<<[caller,callee] if callee
    end
  end
end
seeds=lost.map{|k|ids.fetch(k)}
raise unless (seeds-scanned).empty?
edges.uniq!
rules=seeds.map{|id|{head:id,needs:[],current:true}}+edges.map{|i,j|{head:i,needs:[j],current:true}}
trace=seeds.dup
trace.each{|j|edges.each{|i,k|trace<<i if k==j && !trace.include?(i)}}
raise unless trace.size>seeds.size
extra=(scanned-trace).first
raise unless extra
samples=[trace,seeds,trace.drop(1),trace+[extra],trace.reverse].map{|xs|{rules:rules,trace:xs}}
Dir.mkdir(out)
file="#{out}/rules.json"
File.write(file,JSON.generate(samples))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/Saturation.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true,false,false,false,false]
File.write("#{out}/impact.json",JSON.generate({sources:sources,edges:edges,scanned:scanned,affected:trace.map{|i|decls.fetch(i)}}))
p [scanned.size,edges.size,seeds.size,trace.size,trace.drop(seeds.size).map{|i|JSON.parse(decls[i]).last}]
ledger=JSON.parse(pin(ARGV.fetch(4),"b831ff4031ef0db369d221b00673c398f9aa9ad4439e1bd6fd2526f0858cef3b"))
groups=ledger.group_by{|r|JSON.generate([r["path"],*r["key"].take(3)])}
raise unless groups.keys.sort==decls.sort && ledger.size==943
counts=[[],seeds,trace].map do |drop|
  mask=groups.map do |k,rs|
    rs.map{|r|!drop.include?(ids.fetch(k)) && %w[fill same corrected].include?(r["status"])}
  end
  [mask.flatten.count(true),mask.count(&:all?),mask.count{|x|x.any? && !x.all?},mask.count(&:none?)]
end
File.write("#{out}/withdrawn.json",JSON.generate(trace.flat_map{|i|groups.fetch(decls[i]).map{|r|r["line"]}}))
p counts
