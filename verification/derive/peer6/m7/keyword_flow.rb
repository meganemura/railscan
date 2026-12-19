require_relative "forward_catalog"
require "prism"
app,root,inventory,out=ARGV
other=JSON.parse(pin(inventory,"b6e23bbb52138fa34f16664b8afdf99bc61dab42eed05261e12aa147f036e2a1")).last
b,map=builder(root)
def atoms(t)
  case t
  when RBS::Types::Optional then atoms(t.type)+["nil"]
  when RBS::Types::Union then t.types.flat_map{|x|atoms(x)}
  when RBS::Types::ClassInstance
    raise unless t.args.empty?
    [t.name.to_s]
  else raise t.to_s
  end
end
def nodes(n)
  ns=[n]
  ns.each{|k|ns.concat(k.compact_child_nodes)}
end
rows=DATA.map do |line|
  sha,owner,file=line.split
  path="app/models/#{file}.rb"
  tree=Prism.parse(pin("#{app}/#{path}",sha))
  raise unless tree.success?
  klass=tree.value.statements.body.first
  raise owner unless klass.constant_path.slice==owner
  d=b.build_singleton(map.fetch("::"+owner))
  hits=nodes(klass).grep(Prism::DefNode).filter_map do |f|
    n=nodes(f).grep(Prism::CallNode).find{|x|!x.receiver && x.name==:create!}
    [f,n] if n
  end
  raise unless hits.one?
  f,n=hits.first
  raise unless (f.receiver && Prism::SelfNode===f.receiver) ||
    klass.body.body.grep(Prism::SingletonClassNode).any?{|s|Prism::SelfNode===s.expression && s.body.body.include?(f)}
  id=[path,n.location.start_offset,"create!"]
  raise unless other.include?(id) && n.arguments.arguments.one? && !n.block
  entry=d.methods.fetch(f.name)
  raise unless entry.method_types.one? && bound(entry,"::"+owner)
  et=entry.method_types.first.type
  inputs=et.required_keywords.merge(et.optional_keywords)
  target=d.methods.fetch(:create!)
  raise unless bound(target,"::"+owner)
  ct=target.method_types.select{|m|m.type.optional_keywords.any? && m.type.required_keywords.empty? && m.type.required_positionals.empty? && !m.block&.required}
  raise unless ct.one?
  dest=ct.first.type
  actual=n.arguments.arguments.first.elements
  edges=actual.map do |pair|
    raise unless Prism::AssocNode===pair && Prism::SymbolNode===pair.key
    key=pair.key.unescaped
    value=pair.value
    alt=nil
    source=case value
    when Prism::LocalVariableReadNode
      atoms(inputs.fetch(value.name).type)
    when Prism::OrNode
      raise unless value.slice=="family_id || SecureRandom.uuid"
      alt=["::String"]
      atoms(inputs.fetch(value.left.name).type)
    when Prism::CallNode
      case value.slice
      when "EXPIRES_IN.from_now" then ["::Time","::ActiveSupport::TimeWithZone"]
      when "generate_code" then atoms(d.methods.fetch(:generate_code).method_types.fetch(0).type.return_type)
      when /\AOauth::TokenDigester\.digest\(raw_(code|token|device_code)\)\z/
        helper=b.build_singleton(map.fetch("::Oauth::TokenDigester")).methods.fetch(:digest)
        raise unless helper.method_types.one?
        atoms(helper.method_types.first.type.return_type)
      else raise value.slice
      end
    else raise value.type.to_s
    end
    {key:key,expression:value.slice,source:source,fallback:alt,target:atoms(dest.optional_keywords.fetch(key.to_sym).type)}
  end
  {id:id,owner:"::"+owner,keys:actual.map{|p|p.key.unescaped},result:dest.return_type.to_s,edges:edges}
end
bad=rows.flat_map{|r|[r.merge(edges:r[:edges].drop(1)),r.merge(edges:r[:edges].map{|e|e.merge(target:["untyped"])})]}
bad<<rows.last.merge(edges:rows.last[:edges].map{|e|e.merge(fallback:nil)})
Dir.mkdir(out)
file="#{out}/edges.json"
File.write(file,JSON.generate(rows+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/KeywordFlow.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*6+[false]*13
p rows.sum{|r|r[:edges].size}
__END__
b4c1825b4facd81d48c6e0d97b3907fb5126ea10e9e7d416522f6769924451f8 ApiToken api_token
030b372dd294692280946880335a43f58f82a420d5589aa9d7dbb40519185ba2 Session session
697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef Oauth::AccessToken oauth/access_token
dc9977c8c5133f0c2e371395c336ebd0c0fdde411beb7721e44dbfb6942af4a1 Oauth::AuthorizationCode oauth/authorization_code
8a675c2866ee162a4eead75d3d22d315e3bb05ba8804fbb75a9ee5b812b3fa52 Oauth::DeviceGrant oauth/device_grant
57bde4111a429e25cf5c6ad3ea92c925f33b59ef5b78bc1c74ce6521aaa53f88 Oauth::RefreshToken oauth/refresh_token
