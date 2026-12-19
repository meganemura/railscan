require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
gaps=JSON.parse(File.read(ARGV.fetch(4)))
pin=Digest::SHA256.file("tmp/locked1665/concern.rb").hexdigest
raise unless pin=="850de3c59e39a3e457764c5ced2c3257d9487a4816d1d0c7008b2ba7ee840d84"
facts=JSON.parse(File.read(full+"/facts.json"))
ns=facts.fetch("namespaces").to_h { |r| [r.fetch("name"),r] }
held=ENV.fetch("HOLD","").split(",")
sources={}
gaps["locations"].map(&:first).uniq.each do |path|
  tree=Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.statements.body.grep(Prism::ModuleNode).each do |mod|
    next unless Prism::StatementsNode===mod.body
    mod.body.body.grep(Prism::CallNode).each do |call|
      next unless call.name==:class_methods && !call.receiver && Prism::BlockNode===call.block
      call.block.body.body.grep(Prism::DefNode).each do |n|
        pos=[path,n.name_loc.start_line,n.name_loc.start_column]
        next unless gaps["locations"].any? { |l| l.take(3)==pos }
        key=[mod.constant_path.slice.delete_prefix("::")+"::ClassMethods",n.name.to_s]
        raise if sources.key?(key)
        inner=[]
        n.body.breadth_first_search do |send|
          if Prism::CallNode===send && (!send.receiver || Prism::SelfNode===send.receiver)
            inner<<[send.name.to_s,send.location.start_line,send.location.start_column]
          end
          false
        end
        sources[key]=[pos,Digest::SHA256.hexdigest(n.slice),inner]
      end
    end
  end
end
def chain(ns,receiver)
  seen=[]
  while (r=ns[receiver])
    raise if seen.include?(receiver)
    seen<<receiver
    receiver=r["superclass"]
  end
  seen
end
rows=gaps.fetch("matched").map do |(owner,kind,name),slots|
  raise unless kind=="false"
  owner=owner.delete_prefix("::")
  pos,body,inner=sources.fetch([owner,name])
  methods=ns.fetch(owner)["defined_methods"].select { |m| !m["singleton"] && m["name"]==name }
  raise unless methods.one?
  visibility=methods.first.fetch("visibility")
  contexts=ns.keys.filter_map do |receiver|
    lineage=chain(ns,receiver)
    i=lineage.index { |h| ns[h]["extends"].include?(owner) }
    next unless i
    prefix=lineage.take(i+1)
    deps=["engine","body/#{body}","definition/#{owner}/#{name}"]
    blockers=[]
    prefix.each do |h|
      deps+=["super/#{h}","extensions/#{h}","singleton/#{h}/#{name}"]
      rec=ns[h]
      %w[defined_methods generated_methods gem_methods].each do |k|
        blockers<<[h,k] if rec.fetch(k,[]).any? { |m| Hash===m && m["singleton"] && m["name"]==name }
      end
      rec["extends"].each do |other|
        next if other==owner
        deps<<"definition/#{other}/#{name}"
        blockers<<[other,"competing or missing"] if !ns[other] || ns[other]["defined_methods"].any? { |m| !m["singleton"] && m["name"]==name }
      end
    end
    lost=held & deps
    recheck=inner.flat_map { |m,_,_| prefix.flat_map { |h| ["singleton/#{h}/#{m}", "extensions/#{h}"] } }.uniq
    {body_recheck:recheck,body_lost:recheck & held,receiver:receiver,host:prefix.last,prefix:prefix,depends:deps,blocked:blockers,lost:lost,
     conditional:blockers.empty? && lost.empty?}
  end
  mixin=owner.delete_suffix("::ClassMethods")
  instances=ns.keys.select { |r| chain(ns,r).any? { |h| ns[h]["includes"].include?(mixin) } }
  {owner:owner,instances:instances,name:name,visibility:visibility,possible_self_sends:inner,site:pos,body:body,slots:slots,contexts:contexts}
end
all=rows.flat_map { |r| r[:contexts] }
counts={definitions:rows.size,private:rows.count { |r| r[:visibility]=="private" },pairs:all.size,body_rechecks:all.count { |c| c[:body_lost].any? },
  direct:all.count { |c| c[:prefix].one? },conditional:all.count { |c| c[:conditional] },lost:all.count { |c| c[:lost].any? }}
p counts
File.write(out,JSON.pretty_generate(boot:boot,pin:pin,counts:counts,rows:rows,
 requires:["only recorded class receivers, complete singleton and extension tables, no extra prepend, refinements or reload",
 "standard Concern inclusion, body unchanged, visibility enforced separately at each call"],
 limits:["receiver contexts only, not observed calls, no exact target proof"],verified:false,rename:false))
