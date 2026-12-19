require_relative "forward_catalog"
require "prism"
app,root,out=ARGV
audit=JSON.parse(pin("#{root}/partition.json","1c0328aa57cffffb0c90a28d5b3cb476337ee8ee804e7614354992ae3040c57c")).first
path="test/lib/vips_loader_policy_test.rb"
tree=Prism.parse(pin("#{app}/#{path}","94fc8963bc5c45706aa44d59c77b1ce9234921c2070c2ae13430efa8a20fe769"))
raise unless tree.success?
ns=[tree.value]
ns.each{|n|ns.concat(n.compact_child_nodes)}
calls=ns.grep(Prism::CallNode)
edges=calls.select{|x|x.name==:assert_loader_blocked}
raise unless edges.size==6 && edges.all?{|x|Prism::StringNode===x.arguments.arguments.fetch(1)}
l=RBS::EnvironmentLoader.new
l.add(library:"tempfile")
b=RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(l).resolve_type_names)
m=b.build_singleton(RBS::TypeName.parse("::Tempfile")).methods.fetch(:create)
branches=m.method_types.select{|o|o.block&.required}
raise unless branches.one? && m.method_types.size==2
fn=branches.first
tuple=fn.type.optional_positionals.first.type.types.grep(RBS::Types::Tuple).fetch(0)
rows=calls.select{|n|n.name==:create && n.receiver&.slice=="Tempfile"}.map do |n|
  raise unless Prism::BlockNode===n.block && n.arguments.arguments.size==2
  name,kwargs=n.arguments.arguments
  raise unless kwargs.slice=="binmode: true" && name.elements.size==2
  raise unless name.elements.all?{|e|Prism::StringNode===e || (Prism::LocalVariableReadNode===e && e.name==:extension)}
  site=JSON.generate([path,n.location.start_offset,"create",n.location.end_offset])
  raise unless audit["missing"].delete(site)
  audit["entries"]<<{site:site,deps:[path,"source","dispatch","tempfile","binmode","cleanup"]}
  {basename:tuple.types.map(&:to_s),binmode:"bool",file:fn.block.type.required_positionals.first.type.to_s,
   blockResult:fn.block.type.return_type.to_s,callResult:fn.type.return_type.to_s}
end
raise unless rows.size==2
bad=rows.flat_map{|r|[r.merge(file:"untyped"),r.merge(callResult:"::File"),r.merge(binmode:"untyped")]}
Dir.mkdir(out)
file="#{out}/rows.json"
File.write(file,JSON.generate(rows+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/BlockCreate.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*2+[false]*6
file="#{out}/partition.json"
File.write(file,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [audit["entries"].size,audit["missing"].size]
