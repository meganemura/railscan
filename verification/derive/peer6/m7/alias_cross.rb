require_relative "forward_catalog"
require "prism"
app, final, cut, ledger, out = ARGV
keys = JSON.parse(pin("#{final}/certificate.json","fd35469aa8f2288c8de359d608af4d2543a5bc7375ace425187f40037bacb585")).first.map{|x|JSON.parse(x.fetch("key"))}
lost = JSON.parse(pin(cut,"a41324a030f1281f64a1494d1f113719080cb215bd956b1b38685cd9906fad80")).values.flatten
seeds = lost.map{|s|keys.index(JSON.parse(s)) or raise}
rows = JSON.parse(pin(ledger,"b831ff4031ef0db369d221b00673c398f9aa9ad4439e1bd6fd2526f0858cef3b"))
groups = rows.group_by{|r|[r["path"],*r["key"].take(3)]}
raise unless groups.keys.sort == keys.sort && keys.map{|k|k.drop(1)}.uniq.size == 613
by_name = keys.each_index.group_by{|i|keys[i].last}
files = {}
defs = Hash.new{|h,k|h[k]=[]}
sites = []
Dir.glob("{app,lib,test}/**/*.rb",base:app).sort.each do |path|
  src = File.binread("#{app}/#{path}")
  files[path] = Digest::SHA256.hexdigest(src)
  tree = Prism.parse(src)
  raise path unless tree.success?
  walk = lambda do |n, owner, singleton, caller|
    case n
    when Prism::ClassNode, Prism::ModuleNode
      part = n.constant_path.slice
      walk.call(n.body,part.start_with?("::") ? part : "#{owner}::#{part}",false,nil) if n.body
      next
    when Prism::SingletonClassNode
      walk.call(n.body,owner,true,nil) if n.body && Prism::SelfNode===n.expression
      next
    when Prism::DefNode
      next if n.receiver && !(Prism::SelfNode===n.receiver)
      sign = [owner,(singleton || !!n.receiver).to_s,n.name.to_s]
      caller = by_name.fetch(sign.last,[]).find{|i|keys[i].drop(1)==sign}
      next unless caller
      defs[caller] << [path,n.location.start_line]
    when Prism::CallNode
      if !caller && !n.receiver && n.name == :class_methods && Prism::BlockNode===n.block
        walk.call(n.block,owner+"::ClassMethods",false,nil)
        next
      end
      if caller && (targets = by_name[n.name.to_s])
        r = n.receiver
        direct = Prism::CallNode===r && r.name==:new
        constant = direct ? r.receiver : r
        local = !r || Prism::SelfNode===r
        targets.each do |j|
          _,o,s,_ = keys[j]
          mode = if local && keys[caller][1,2]==[o,s]
            :local
          elsif (Prism::ConstantReadNode===constant || Prism::ConstantPathNode===constant) &&
              "::"+constant.slice.delete_prefix("::")==o && s==(!direct).to_s
            :constant
          else
            :name
          end
          sites << [caller,j,mode,path,n.location.start_offset]
        end
      end
    end
    n.compact_child_nodes.each{|child|walk.call(child,owner,singleton,caller)}
  end
  walk.call(tree.value,"",false,nil)
end
raise unless files.size==202 && seeds.all?{|i|defs.fetch(i).one?}
Dir.mkdir(out)
missing = keys.each_index.reject{|i|defs.key?(i)}
p [defs.size,missing.size,defs.count{|_,v|v.size>1},sites.size]
File.write("#{out}/inventory.json",JSON.generate({keys:keys,files:files,definitions:defs,missing:missing,sites:sites}))
batches = []
before = keys.map{|k|groups.fetch(k).map{|r|%w[fill same corrected].include?(r["status"])}}
prior = seeds
[:local,:constant,:name].each_with_index do |mode,level|
  edges = sites.filter_map{|i,j,k,*_|[i,j] if [:local,:constant,:name].index(k)<=level}.uniq
  rules = seeds.map{|id|{head:id,needs:[],current:true}}+edges.map{|i,j|{head:i,needs:[j],current:true}}
  trace = seeds.dup
  trace.each{|j|edges.each{|i,k|trace<<i if k==j && !trace.include?(i)}}
  extra = (keys.each_index.to_a-trace).fetch(0)
  samples = [trace,trace.drop(1),trace+[extra],trace.take(trace.size-1)].map{|xs|{rules:rules,trace:xs}}
  file = "#{out}/#{mode}.json"
  File.write(file,JSON.generate(samples))
  log,ok = Open3.capture2e("lean","--run","#{__dir__}/Saturation.lean",file)
  raise log unless ok.success? && JSON.parse(log.lines.last)==[true,false,false,false]
  mask = keys.each_with_index.map{|k,i|groups.fetch(k).map{|r|!trace.include?(i) && %w[fill same corrected].include?(r["status"])}}
  p [mode,edges.size,trace.size,mask.flatten.count(true),mask.count(&:all?),mask.count{|x|x.any? && !x.all?},mask.count(&:none?)]
  p (trace-prior).take(12).map{|i|keys[i].last}
  batch = {rules:rules,trace:trace,before:before,after:mask}
  stale = mask.map(&:dup)
  stale[seeds.first][0] = true
  batches.concat([batch,batch.merge(after:stale),batch.merge(after:mask.drop(1))])
  prior = trace
end
file = "#{out}/slots.json"
File.write(file,JSON.generate(batches))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/AliasMask.lean",file)
expected = [[873,567,24,22],[867,563,24,26],[577,383,21,209]]
raise log unless ok.success? && JSON.parse(log.lines.last)==expected.flat_map{|v|[v,[],[]]}
puts log
