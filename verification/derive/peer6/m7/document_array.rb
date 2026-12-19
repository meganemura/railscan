require "json"
require "digest"
require "rbs"
require "prism"
require "open3"
app,root,out=ARGV
src=File.read("#{app}/app/models/embed_provider.rb")
sha=Digest::SHA256.hexdigest(src)
raise unless sha=="8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec"
tree=Prism.parse(src)
raise unless tree.success?
sites=[]
visit=lambda do |n,m|
  m=n.name if Prism::DefNode===n
  if Prism::CallNode===n && n.name==:Array
    raise unless n.receiver.nil? && !n.block && n.arguments.arguments.one?
    sites<<[m,n.location.start_line,n.location.start_offset,n.slice]
  end
  n.each_child_node{|x|visit.call(x,m)}
end
visit.call(tree.value,nil)
raise unless sites.map(&:first)==%i[build normalize_config normalize_config initialize]
decls=RBS::Parser.parse_signature(File.read("#{root}/sig/embed_provider.rbs")).last
ms=decls.find{|c|c.name.to_s=="::EmbedProvider"}.members.grep(RBS::AST::Members::MethodDefinition)
%i[build normalize_config].each do |m|
  hits=ms.select{|d|d.kind==:singleton && d.name==m}
  raise unless hits.one? && hits.first.overloads.one? &&
    hits.first.overloads.first.method_type.type.required_positionals.map{|p|p.type.to_s}==["::oauth_json_value"]
end
json=File.read("#{root}/sig/oauth_json_value.rbs")
raise unless json.strip=="type oauth_json_value = nil | bool | ::String | ::Integer | ::Float | ::Array[::oauth_json_value] | ::Hash[::String, ::oauth_json_value]"
# Site-local candidates, not changes to Kernel.Array or checker diagnostics.
forms=["::Array[::oauth_json_value]","[::oauth_json_value]"]
shapes=forms.map do |t|
  x=RBS::Parser.parse_type(t)
  case x
  when RBS::Types::Tuple
    raise unless x.types.map(&:to_s)==["::oauth_json_value"]
    "one"
  when RBS::Types::ClassInstance
    raise unless x.name.to_s=="::Array" && x.args.map(&:to_s)==["::oauth_json_value"]
    "many"
  else raise
  end
end
Dir.mkdir(out)
path="#{out}/cases.json"
File.write(path,JSON.generate(shapes*3))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"DocumentArray.lean"),path)
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true,false]*3
# Ruby examples check conversion at the boundary, not arbitrary Ruby execution.
obj={"hosts"=>["a","b"],"attributes"=>["x","y"]}
env=JSON.parse(JSON.generate(obj))
raise unless [env].grep(Hash)==[obj] && Array(obj).grep(Hash).empty?
witnesses=[[obj,obj],obj["hosts"],obj["attributes"]]
raise unless witnesses.all?{|xs|Array(xs).size==2}
File.write("#{out}/ledger.json",JSON.pretty_generate({sha:sha,sites:sites.take(3),separate:sites.last,
  candidates:forms,requires:["closed document input and standard conversion; array elements unmodified",
  "guard precedes normal constructor, no custom coercion or map/filter_map overrides",
  "parser recovery distinct from successful JSON null"],verified:false}))
p [sites.map{|s|s[1]},shapes]
