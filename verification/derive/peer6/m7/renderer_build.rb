require_relative "forward_catalog"
require "prism"
app,root,partition,gem_path,core,out=ARGV
pin(gem_path,"8ad1889c0355ff4c47174af14edd06d62f45a326da1da6e8a121d59bdcd2e9e9")
raise unless File.read("#{app}/Gemfile.lock").include?("redcarpet (3.6.0)")
audit=JSON.parse(pin(partition,"3df43f7e184a737e6177b2632194c79844accd3cc1a104bfcae3530ae3018b34")).first
sources=DATA.map do |line|
  path,sha=line.split
  tree=Prism.parse(pin("#{app}/#{path}",sha))
  raise unless tree.success?
  ns=[tree.value]
  ns.each{|x|ns.concat(x.compact_child_nodes)}
  [path,ns]
end.to_h
origin="lib/rails_ext/action_text_markdown.rb"
names=%w[DEFAULT_RENDERER_OPTIONS DEFAULT_MARKDOWN_EXTENSIONS]
keys=names.map do |name|
  node=sources.fetch(origin).grep(Prism::ConstantWriteNode).find{|x|x.name.to_s==name}
  raise unless Prism::HashNode===node.value
  node.value.elements.map do |x|
    raise unless Prism::SymbolNode===x.key && [:true_node,:false_node].include?(x.value.type)
    x.key.value
  end
end
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
types=keys.map{|ks|"{ "+ks.map{|k|"#{k}: bool"}.join(", ")+" }"}
file="#{out}/sig/action_text/markdown.rbs"
src=pin(file,"d8bd99de93594bd19fb2fca372e775eecffce3dad0898e5d2626674ade4bc766")
names.zip(types).each{|k,t|raise unless src.sub!("  #{k}: untyped\n","  #{k}: #{t}\n")}
File.binwrite(file,src)
file="#{out}/sig/redcarpet/render/html.rbs"
src=pin(file,"0fc613c0deaaa90c84ad827af2eaa1deba888dc245e46793d506be06eef30c21")
raise unless src.sub!("(*untyped) ?{ (untyped) -> untyped } -> void","(#{types.first}) -> void")
File.binwrite(file,src)
file="#{out}/sig/redcarpet/markdown.rbs"
src=pin(file,"a71a459c5145820bda38fb17406afccc8fcf19d6acf0301d8c381694dcf6cd5c")
raise unless src.sub!("def self.new: (*untyped) ?{ (untyped) -> untyped } -> untyped",
  "def self.new: (::Redcarpet::Render::Base, #{types.last}) -> ::Redcarpet::Markdown")
File.binwrite(file,src)
b,map=builder(out)
single=lambda do |owner,method|
  m=b.build_singleton(map.fetch(owner)).methods.fetch(method)
  raise unless bound(m,owner) && m.method_types.one?
  m.method_types.first.type
end
profiles=names.zip(keys).map do |name,ks|
  t=b.env.constant_decls.fetch(RBS::TypeName.parse("::ActionText::Markdown::#{name}")).decl.type
  raise unless t.fields.keys.map(&:to_s)==ks && t.optional_fields.empty?
  {keys:ks,actual:["bool"]*ks.size,decoded:t.fields.values.map(&:to_s)}
end
md=single.call("::Redcarpet::Markdown",:new)
raise unless md.required_positionals.last.type.to_s==types.last
sites=[]
rows=sources.map do |path,ns|
  calls=ns.grep(Prism::CallNode).select{|n|n.name==:new}
  inner=calls.find{|n|%w[Redcarpet::Render::HTML MarkdownRenderer].include?(n.receiver&.slice)}
  outer=calls.find{|n|n.receiver&.slice=="Redcarpet::Markdown"}
  prefix=path==origin ? "" : "ActionText::Markdown::"
  raise unless inner.arguments.arguments.map(&:slice)==[prefix+names.first] &&
    outer.arguments.arguments.size==2 && outer.arguments.arguments.last.slice==prefix+names.last
  arg=outer.arguments.arguments.first
  if path==origin
    raise unless arg.equal?(inner)
  else
    raise unless Prism::LocalVariableReadNode===arg && arg.name==:renderer &&
      ns.grep(Prism::LocalVariableWriteNode).any?{|x|x.name==:renderer && x.value.equal?(inner)}
  end
  [inner,outer].each do |n|
    id=JSON.generate([path,n.location.start_offset,"new",n.location.end_offset])
    raise unless audit["missing"].include?(id)
    sites<<{site:id,deps:[origin,path,"source","dispatch","effective_rbs","redcarpet","options"].uniq}
  end
  owner="::"+inner.receiver.slice
  ctor=single.call(owner,:new)
  if owner=="::MarkdownRenderer"
    raise unless ctor.rest_positionals.type.to_s=="::Hash[::Symbol, bool]" && ctor.required_positionals.empty?
  else
    raise unless ctor.required_positionals.map{|p|p.type.to_s}==[types.first]
  end
  ancestors=b.build_instance(map.fetch(owner)).ancestors.ancestors.map{|x|x.name.to_s}
  receiver,key=case path
  when origin then ["::ActionText::Markdown",:renderer]
  when "lib/markdown_renderer.rb" then [owner,:build]
  else ["::Page",:preview_renderer]
  end
  ty=single.call(receiver,key).return_type
  published=RBS::Types::Union===ty ? ty.types.map(&:to_s) : [ty.to_s]
  {options:profiles.first,extensions:profiles.last,owner:owner,ancestors:ancestors,inner:ctor.return_type.to_s,
   accepts:md.required_positionals.first.type.to_s,outer:md.return_type.to_s,published:published}
end
bad=rows.flat_map{|r|[r.merge(ancestors:[]),r.merge(inner:"::Object"),r.merge(published:[]),
  r.merge(options:r[:options].merge(keys:["link_attributes"])),r.merge(extensions:r[:extensions].merge(decoded:[]))]}
data="#{out}/rows.json"
File.write(data,JSON.generate(rows+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>core},"lean","--run","#{__dir__}/RendererBuild.lean",data)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*3+[false]*15
audit["entries"].concat(sites)
audit["missing"]-=sites.map{|s|s[:site]}
file="#{out}/partition.json"
File.write(file,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [audit["entries"].size,audit["missing"].size]
__END__
lib/rails_ext/action_text_markdown.rb e788e56970549cd7c45349e1c87cdccb95ca7459f07dc99ba13157ed13060293
lib/markdown_renderer.rb d184acf52ca069889ad8fa1ec674d470bb03ef7b60941a653cfd6ebbd4998bbe
app/models/page.rb 4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde
