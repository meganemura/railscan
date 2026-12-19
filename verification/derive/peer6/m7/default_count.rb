require_relative "forward_catalog"
require "prism"
app,root,out=ARGV
audit=JSON.parse(pin("#{root}/partition.json","da7ef9da6c2520978e3341adb75458d56bea12575c9a806639b9ef6f0912ae1c")).first
path="lib/markdown_renderer.rb"
tree=Prism.parse(pin("#{app}/#{path}","d184acf52ca069889ad8fa1ec674d470bb03ef7b60941a653cfd6ebbd4998bbe"))
raise unless tree.success?
ns=[tree.value]
ns.each{|x|ns.concat(x.compact_child_nodes)}
writes=ns.grep(Prism::InstanceVariableWriteNode).select{|n|n.name==:@id_counts}
raise unless writes.one?
n=writes.first.value
raise unless n.slice=="Hash.new(0)"
reads=ns.grep(Prism::InstanceVariableReadNode).select{|x|x.name==:@id_counts}
raise unless reads.size==3
reads.each do |x|
  parent=ns.find{|node|node.compact_child_nodes.include?(x)}
  raise unless ["@id_counts[base_id]","@id_counts[base_id] += 1"].include?(parent.slice)
end
site=JSON.generate([path,n.location.start_offset,"new",n.location.end_offset])
raise unless audit["missing"].delete(site)
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
file="#{out}/sig/markdown_renderer.rbs"
src=pin(file,"28c4c14fd4e352017efc4704eefc4dd117a0b12e7ea1500f53c8f5946b449a1b")
raise unless src.sub!("@id_counts: ::Hash[untyped, ::Integer]","@id_counts: ::Hash[::String, ::Integer]")
File.binwrite(file,src)
b,map=builder(out)
ctor=b.build_singleton(map.fetch("::Hash")).methods.fetch(:new)
raise unless ctor.method_types.any?{|m|m.to_s=="[unchecked out K, unchecked out V] (?V default_value, ?capacity: ::int) -> ::Hash[K, V]"}
owner=b.build_instance(map.fetch("::MarkdownRenderer"))
t=owner.instance_variables.fetch(:@id_counts).type
raise unless t.name.to_s=="::Hash" && t.args.size==2
fn=owner.methods.fetch(:unique_id)
raise unless fn.accessibility==:private && fn.method_types.one?
r={key:t.args.first.to_s,value:t.args.last.to_s,seed:n.arguments.arguments.first.value,
   result:fn.method_types.first.type.return_type.to_s}
file="#{out}/rows.json"
File.write(file,JSON.generate([r,r.merge(key:"untyped"),r.merge(value:"::String"),r.merge(seed:-1),r.merge(result:"nil")]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/DefaultCount.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*4
audit["entries"]<<{site:site,deps:[path,"source","dispatch","effective_rbs","parameterize","hash_default"]}
file="#{out}/partition.json"
File.write(file,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [audit["entries"].size,audit["missing"].size]
