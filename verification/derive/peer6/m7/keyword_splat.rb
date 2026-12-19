require_relative "forward_catalog"
require "prism"
app,root,partition,core,out=ARGV
audit=JSON.parse(pin(partition,"905ba4fca9cc9ced47d74a28f8ca6095aaf6b2fc45071e9772eda4b691c9c698")).first
path="app/models/embed_provider.rb"
tree=Prism.parse(pin("#{app}/#{path}","8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec"))
raise unless tree.success?
ns=[tree.value]
ns.each{|x|ns.concat(x.compact_child_nodes)}
calls=ns.grep(Prism::CallNode).select{|x|x.name==:new && !x.receiver}
raise unless calls.one? && calls.first.slice=="new(**attributes)"
n=calls.first
site=JSON.generate([path,n.location.start_offset,"new",n.location.end_offset])
raise unless audit["missing"].delete(site)
b,map=builder(root)
owner="::EmbedProvider"
d=b.build_singleton(map.fetch(owner))
read=lambda do |name,visibility|
  m=d.methods.fetch(name)
  raise unless m.defined_in.to_s==owner && m.accessibility==visibility && m.method_types.one?
  o=m.method_types.first
  raise if o.block&.required
  o.type
end
ctor=read.call(:new,:public)
raise unless ctor.required_positionals.empty? && ctor.trailing_positionals.empty? && !ctor.rest_keywords
norm=read.call(:normalize_config,:private).return_type
raise unless RBS::Types::Optional===norm && norm.type.optional_fields.empty?
build=read.call(:build,:private).return_type
raise unless build.name.to_s=="::Array" && ctor.return_type.to_s==owner
kw=lambda{|keys|keys.map{|k,p|[k.to_s,p.type.to_s]}}
r={supplied:norm.type.fields.map{|k,v|raise unless Symbol===k;[k.to_s,v.to_s]},
   required:kw.call(ctor.required_keywords),optional:kw.call(ctor.optional_keywords),
   owner:owner,element:build.args.first.to_s}
bad=r[:required].map{|f|r.merge(supplied:r[:supplied]-[f])}
bad<<r.merge(optional:[])<<r.merge(supplied:r[:supplied]*2)<<r.merge(element:"nil")
Dir.mkdir(out)
file="#{out}/rows.json"
File.write(file,JSON.generate([r]+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>core},"lean","--run","#{__dir__}/KeywordSplat.lean",file)
raise [r,log].inspect unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*bad.size
audit["entries"]<<{site:site,deps:[path,"source","effective_rbs","dispatch","normalize","json"]}
file="#{out}/partition.json"
File.write(file,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [audit["entries"].size,audit["missing"].size]
