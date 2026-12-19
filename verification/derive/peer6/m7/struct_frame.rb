require_relative "forward_catalog"
require "prism"
app,root,audit,out=ARGV
a=JSON.parse(pin(audit,"111e25d6c7fead525760e8bde88fb367a6c522261655d039a66522386e05ed0a")).first
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
sites=[]
rows=DATA.map do |line|
  path,sha,owner,file,digest=line.split
  tree=Prism.parse(pin("#{app}/#{path}",sha))
  raise unless tree.success?
  ns=[tree.value]
  ns.each{|n|ns.concat(n.compact_child_nodes)}
  calls=ns.grep(Prism::CallNode).select{|n|n.name==:new}
  defs=calls.select{|n|n.receiver&.slice=="Struct"}
  raise unless defs.one?
  decl=defs.first
  fields=decl.arguments.arguments.map{|x|raise unless Prism::SymbolNode===x;x.value}
  named=owner!="-"
  if named
    name=owner.split("::").last
    raise unless ns.grep(Prism::ConstantWriteNode).any?{|n|n.name.to_s==name && n.value.equal?(decl)}
    target="#{out}/sig/#{file}.rbs"
    src=pin(target,digest)
    # Limit the two construction routes to the observed full positional profile.
    params=src.lines.find{|l|l.start_with?("  def self.new: ")}.split("new: ").last
    params=params.gsub(/(?<=\(|, )\?(?=::|\[)/,"")
    fields.each do |key|
      ty=src.lines.find{|l|l.start_with?("  def #{key}: ")}.split(" -> ").last.strip
      raise if ty.include?("untyped")
      raise unless src.sub!("  def #{key}=: (untyped) ?{ (?) -> untyped } -> untyped\n",
        "  def #{key}=: (#{ty}) ?{ (?) -> untyped } -> #{ty}\n")
    end
    raise unless src.sub!(/^  def self\.new: .*\n +\| .*\n  def self\.\x60\[\]\x60: .*\n +\| .*\n/,"  def self.new: #{params}  def self.`[]`: #{params}")
    File.binwrite(target,src)
  end
  hits=calls.select{|n|named ? n.receiver&.slice==name : n.receiver.equal?(decl)}
  raise unless hits.one?
  use=hits.first
  [decl,use].each do |n|
    id=JSON.generate([path,n.location.start_offset,"new",n.location.end_offset])
    raise unless a.fetch("missing").include?(id)
    sites<<id
  end
  [owner,fields,use.arguments.arguments.map(&:slice)]
end
raise unless sites.uniq.size==6
b,map=builder(out)
type=lambda do |owner,single,name|
  id=map.fetch(owner)
  m=(single ? b.build_singleton(id) : b.build_instance(id)).methods.fetch(name)
  raise name.to_s unless m.method_types.one? && m.defined_in.to_s==owner
  m.method_types.first.type
end
records=rows.map do |owner,fields,args|
  case owner
  when "::EmbedProvider::Resolution"
    raise unless args==["source","entries","build(entries)"]
    source=type.call("::EmbedProvider",true,:resolve).required_positionals.first.type
    raise unless source.types.map(&:to_s)==["::String?","::oauth_json_value"]
    parse=type.call("::EmbedProvider",true,:parse_environment)
    raise unless parse.return_type.to_s=="::Array[::oauth_json_value]?"
    build=type.call("::EmbedProvider",true,:build)
    raise unless build.required_positionals.first.type.to_s=="::oauth_json_value"
    supplied=[source.to_s,source.types.last.to_s,build.return_type.to_s]
  when "::ClientMetadataDocumentTestHelper::FakeHttp::Response"
    raise unless args==fields
    docs=type.call("::ClientMetadataDocumentTestHelper::FakeHttp",false,:documents).return_type
    raise unless docs.to_s=="::Hash[::String, [ ::String, ::String ]]"
    supplied=docs.args.last.types.map(&:to_s)
  else
    raise unless fields==["terms"] && args==['[ "alpha(beta" ]']
    # Anonymous structural profile only, no nominal class name.
    next({fields:fields,supplied:["::Array[::String]"],required:["::Array[::String]"],readers:["::Array[::String]"]})
  end
  required=[:new,:[]].map do |sel|
    f=type.call(owner,true,sel)
    raise unless f.optional_positionals.empty? && f.optional_keywords.empty? &&
      f.required_positionals.map{|p|p.name.to_s}==fields && f.return_type.to_s=="instance"
    f.required_positionals.map{|p|p.type.to_s}
  end.uniq
  raise unless required.one?
  readers=fields.map{|k|type.call(owner,false,k.to_sym).return_type.to_s}
  fields.zip(readers).each do |k,ty|
    writer=type.call(owner,false,"#{k}=".to_sym)
    raise unless writer.required_positionals.map{|p|p.type.to_s}==[ty] && writer.return_type.to_s==ty
  end
  {fields:fields,supplied:supplied,required:required.first,readers:readers}
end
bad=records.flat_map{|x|[x.merge(supplied:x[:supplied].drop(1)),x.merge(readers:[]),x.merge(required:[])]}
file="#{out}/frames.json"
File.write(file,JSON.generate(records+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/StructFrame.lean",file)
raise [records,log].inspect unless ok.success? && JSON.parse(log.lines.last)==[true]*3+[false]*9
File.write("#{out}/spans.json",JSON.generate(sites))
p records
entries=sites.map{|site|{site:site,deps:["struct_layout","dispatch","effective_rbs","source",JSON.parse(site).first]}}
combined=a.merge("entries"=>a["entries"]+entries,"missing"=>a["missing"]-sites)
file="#{out}/partition.json"
File.write(file,JSON.generate([combined]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [combined["entries"].size,combined["missing"].size]
__END__
app/models/embed_provider.rb 8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec ::EmbedProvider::Resolution embed_provider/resolution fed21e878df1a45efc68f9be968bc356ac6b57d807749504ccd88868199c821a
test/test_helpers/client_metadata_document_test_helper.rb b1775e6fb61033128b9cd4e431ae21e845416c8e8efd4f893735a120b77451e6 ::ClientMetadataDocumentTestHelper::FakeHttp::Response client_metadata_document_test_helper/fake_http/response 6b7c9209ef6aa032a4f148f71efb000e6abbce3abc9d0989e449b3de9f6e0e1b
test/helpers/searches_helper_test.rb 08cb0bc6968b18770819cc963b084666ce9d1f4e46c61f7a9d2df6ae89bd20ce -
