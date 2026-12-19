require_relative "mint_replay"
require "open3"
require "fileutils"
app,base,out=ARGV
pin("#{base}/sig/oauth_json_value.rbs","e32ffdbe0195a389f2d73b85e6e1ddfa977c25d12a48cbae562d84010f6c109e")
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
%w[certificate.json decoded.json].each{|f|FileUtils.cp("#{base}/#{f}",out)}
cases=[]
bad=[]
def methods_of(src)
  RBS::Parser.parse_signature(src).last.first.members.grep(RBS::AST::Members::MethodDefinition)
end
def one(ms,name)
  hits=ms.select{|m|m.name==name}
  raise name.to_s unless hits.one? && hits.first.overloads.one?
  hits.first.overloads.first.method_type.type
end
def counts(ms,fields)
  branches=ms.select{|m|fields.include?(m.name.to_s.delete_suffix("=")) || m.kind==:singleton}.flat_map(&:overloads)
  slots=branches.flat_map do |b|
    t=b.method_type.type
    [t.return_type,*(t.required_positionals+t.optional_positionals+t.optional_keywords.values).map(&:type)]
  end
  [branches.size,slots.size,slots.count{|x|!x.to_s.include?("untyped")}]
end
pins=[
 ["app/models/embed_provider","8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec","embed_provider","Resolution","Resolution.new(source, entries, build(entries))"],
 ["test/test_helpers/client_metadata_document_test_helper","b1775e6fb61033128b9cd4e431ae21e845416c8e8efd4f893735a120b77451e6","client_metadata_document_test_helper/fake_http","Response","Response.new(code, body)"]]
pins.each do |path,sha,stem,name,call|
  raw=pin("#{app}/#{path}.rb",sha)
  nodes=[Prism.parse(raw).value]
  defs=[]
  hits=[]
  until nodes.empty?
    n=nodes.pop
    nodes.concat(n.compact_child_nodes)
    defs<<n.value if Prism::ConstantWriteNode===n && n.name.to_s==name
    hits<<n if Prism::CallNode===n && n.slice==call
  end
  raise unless defs.one? && hits.one? && defs.first.name==:new && defs.first.receiver.slice=="Struct"
  fields=defs.first.arguments.arguments.map{|a|a.unescaped}
  raise unless fields.size==hits.first.arguments.arguments.size
  parent=methods_of(File.read("#{base}/sig/#{stem}.rbs"))
  if name=="Resolution"
    source=one(parent,:resolve).required_positionals.first.type
    entries=one(parent,:build).required_positionals.first.type
    raise unless source.types.last.to_s==entries.to_s && entries.to_s=="::oauth_json_value"
    raise unless one(parent,:parse_environment).return_type.to_s=="::Array[::oauth_json_value]?"
    args=[source,entries,one(parent,:build).return_type].map(&:to_s)
  else
    args=one(parent,:documents).return_type.args.last.types.map(&:to_s)
    raise unless args==%w[::String ::String]
  end
  file="#{out}/sig/#{stem}/#{name.downcase}.rbs"
  src=File.read(file)
  before=counts(methods_of(src),fields)
  fields.zip(args).each do |field,ty|
    raise unless one(methods_of(src),field.to_sym).return_type.to_s=="untyped"
    raise unless src.sub!("def #{field}: () ?{ (?) -> untyped } -> untyped"){|s|s.sub(/untyped$/){ty}}
  end
  File.write(file,src)
  ms=methods_of(File.read(file))
  readers=fields.map{|field|[field,one(ms,field.to_sym).return_type.to_s]}
  c={fields:fields,arguments:args,readers:readers,closed:true,stable:true}
  cases<<c
  bad.concat([c.merge(closed:false),c.merge(stable:false),c.merge(readers:readers.reverse),c.merge(arguments:args.drop(1))])
  p [name,before,counts(ms,fields),readers]
end
file="#{out}/struct.json"
File.write(file,JSON.generate(cases+bad))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"StructRead.lean"),file)
puts log
raise unless status.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*2+[false]*8
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:{},pins:pins,requires:[
  "closed full positional constructors only, no reflective writes, field storage unchanged",
  "resolve tuple, standard JSON arrays or account document, build and documents contracts, string fallback",
  "ordinary Struct reader lookup; no credit for writers or constructor inputs"]}))
loader=RBS::EnvironmentLoader.new
loader.add(path:Pathname("#{out}/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
builder=RBS::DefinitionBuilder.new(env:env)
owners=%w[::EmbedProvider::Resolution ::ClientMetadataDocumentTestHelper::FakeHttp::Response]
effective=owners.zip(cases).map do |owner,c|
  key=env.class_decls.keys.find{|n|n.to_s==owner}
  methods=builder.build_instance(key).methods
  actual=c[:fields].map do |field|
    m=methods.fetch(field.to_sym)
    raise unless m.defined_in==key && m.accessibility==:public && m.method_types.one?
    [field,m.method_types.first.type.return_type.to_s]
  end
  raise owner unless actual==c[:readers]
  [owner,actual]
end
File.write("#{out}/readers.json",JSON.generate(effective))
