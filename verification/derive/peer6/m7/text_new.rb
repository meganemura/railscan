require_relative "forward_catalog"
require "prism"
app,root,core,out=ARGV
audit=JSON.parse(pin("#{root}/partition.json","2ff1f53d2ded08bd20f34446094acaeda004382a466441159f6592e67f91b4e0")).first
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
file="#{out}/sig/action_text/content.rbs"
src=pin(file,"8a4f9fc34946763a532e577c0687b06a27b145a0309165b070e4408d653fe8ab")
raise unless src.sub!("(?untyped content, ?untyped options) ?{ (untyped) -> untyped } -> void","(::String content) -> void")
raise unless src.sub!("def to_plain_text: () ?{ (untyped) -> untyped } -> untyped","def to_plain_text: () -> ::String")
File.binwrite(file,src)
file="#{out}/sig/rqr_code/qr_code.rbs"
src=pin(file,"8509c32c71e8e18c722b55b9b97a2d19920a36e5e6dbb738efb4defa68a2d3f8")
raise unless src.sub!("(untyped string, *untyped args) ?{ (untyped) -> untyped } -> void","(::String string) -> void")
File.binwrite(file,src)
loader=RBS::EnvironmentLoader.new
loader.add(library:"forwardable")
loader.add(path:Pathname("#{out}/sig"))
b=RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(loader).resolve_type_names)
read=lambda do |owner,key|
  m=b.build_instance(RBS::TypeName.parse("::"+owner)).methods.fetch(key)
  raise unless m.method_types.one?
  m.method_types.first.type
end
raise unless read.call("ActionText::Content",:to_plain_text).return_type.to_s=="::String"
sites=[]
rows=DATA.flat_map do |line|
  path,digest,owner,arg=line.split
  tree=Prism.parse(pin("#{app}/#{path}",digest))
  raise unless tree.success?
  ns=[tree.value]
  ns.each{|x|ns.concat(x.compact_child_nodes)}
  calls=ns.grep(Prism::CallNode)
  calls.select{|x|x.name==:new && x.receiver&.slice==owner}.map do |n|
    raise unless n.arguments.arguments.one? && !n.block
    node=n.arguments.arguments.first
    raised=calls.any?{|x|x.name==:raise && x.receiver.nil? && x.arguments&.arguments==[n]}
    raise unless raised==(owner=="NotImplementedError")
    source=case arg
    when "literal"
      raise unless Prism::StringNode===node
      "::String"
    when "attachment_bytes"
      raise unless node.slice==arg
      f=ns.grep(Prism::DefNode).find{|x|x.name==:attachment_bytes}
      raise unless f.body.body.one? && Prism::StringNode===f.body.body.first
      "::String"
    when "html"
      raise unless node.slice==arg
      read.call("Leafable",:text_preview_of).required_positionals.first.type.to_s
    when "html_body"
      raise unless node.slice==arg
      read.call("Page",:rendered_html).return_type.to_s
    when "uid"
      raise unless node.slice==arg
      read.call("Oauth::Client",:uid).return_type.to_s
    when "qr_code_link.url"
      raise unless node.slice==arg
      read.call("QrCodeLink",:url).return_type.to_s
    end
    name="::"+owner
    m=b.build_singleton(RBS::TypeName.parse(name)).methods.fetch(:new)
    raise unless bound(m,raised ? "::Exception" : name) && m.method_types.one?
    o=m.method_types.first
    t=o.type
    raise unless t.required_positionals.size<=1 && t.trailing_positionals.empty? && t.required_keywords.empty? && !o.block&.required
    ty=(t.required_positionals+t.optional_positionals).first.type
    types=RBS::Types::Union===ty ? ty.types : [ty]
    site=JSON.generate([path,n.location.start_offset,"new",n.location.end_offset])
    raise unless audit["missing"].include?(site)
    deps=[path,"source","effective_rbs","dispatch","owner:"+owner,arg]
    deps.concat(["history","app/models/qr_code_link.rb"]) if arg=="qr_code_link.url"
    deps<<"redcarpet" if arg=="html_body"
    sites<<{site:site,deps:deps}
    {ctor:{owner:name,results:[t.return_type.to_s]},source:source,accepted:types.map(&:to_s),raises:raised}
  end
end
raise unless rows.size==7
bad=rows.flat_map{|r|[r.merge(accepted:["untyped"]),r.merge(source:"nil"),r.merge(ctor:r[:ctor].merge(results:[]))]}
file="#{out}/rows.json"
File.write(file,JSON.generate(rows+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>core},"lean","--run","#{__dir__}/TextNew.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*7+[false]*21
audit["entries"].concat(sites)
audit["missing"]-=sites.map{|s|s[:site]}
file="#{out}/partition.json"
File.write(file,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [audit["entries"].size,audit["missing"].size]
__END__
app/controllers/leafables_controller.rb 613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6 NotImplementedError literal
app/controllers/qr_code_controller.rb a0f52b776526076296cb8a3a47b0cbdfbe00be3b0bda9a5e9ed702805d177a22 RQRCode::QRCode qr_code_link.url
app/models/oauth/client/metadata_document.rb 53d64cf64db7b83c10ead153320f1b510dcc998ab2b285428d4bcc50b1c9b810 Oauth::ClientMetadataDocument uid
app/models/page.rb 4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde ActionText::Content html_body
app/models/leafable.rb 68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903 ActionText::Content html
test/controllers/active_storage_authentication_test.rb aeaf026696cec497197766530bb67d2d3f6c9b59d76d14983cab7b6eb6ab4f41 StringIO attachment_bytes
