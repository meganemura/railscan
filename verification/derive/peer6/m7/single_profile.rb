require_relative "forward_catalog"
require "prism"
app,root,partition,api,out=ARGV
audit=JSON.parse(pin(partition,"7bf2ba1c82c565da2c1d905fd7f7bb449e49ee60fc97227a529ed33d0a27c275")).first
%w[key_generator logger message_encryptor message_verifier naming parameter_filter].zip(%w[
96619299426c1b35c1edd40db2b91ce7373ce45529667774938fce66c63d2e0b
49af2d6751ae466e78efecd23ff88b398bebed2c2bc66fc2581c1053e9df81ce
41555ab4e969a78cd84949942f41752c137518ef406b4c843df18ef92ec417cf
abe55c8e040c87914eb0590876bd81d2ce7b51baba99888334afa3ef5747a58c
ffb3cd4ae30304178bd943bc75bfe3a946b00e0122d40a5cde59853bd7f3b702
d9e41be43cab0fd715069a66d2f44016448a3affc9042b3ecdc814804e75edf3
]).each{|base,sha|pin("#{api}/#{base}.rb",sha)}
Dir.mkdir(out)
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
types=%w[Page Picture Section].map{|k|"singleton(::#{k})"}
[
  ["active_model/name","b6fa3d7428dd0169619556812a63e745283b5038d0d2c64266b4ea03899b55c0",types.join(" | ")+" klass"],
  ["active_support/message_encryptor","b0313f3e628038128012659d04505a7d9cb81f95d6b8b0adf908e7e841b9228f","::String secret"],
  ["active_support/message_verifier","6a49ad4360809aa602a64f55dff6429791b8a6f8f6bcf8fa8624c9b948c1e8cd","::String secret, url_safe: bool"]
].each do |base,sha,params|
  file="#{out}/sig/#{base}.rbs"
  src=pin(file,sha)
  raise unless src.sub!(/^  def initialize: .*$/,"  def initialize: (#{params}) -> void")
  File.binwrite(file,src)
end
File.write("#{out}/sig/log_inputs.rbs",<<~RBS,mode:"wx")
  class ::ActiveSupport::Logger < ::Logger
    def initialize: (::StringIO log) -> void
  end
  class ::ActiveSupport::ParameterFilter
    def initialize: (::Array[::String | ::Symbol | ::Regexp] filters) -> void
  end
RBS
l=RBS::EnvironmentLoader.new
l.add(library:"logger")
l.add(path:Pathname("#{out}/sig"))
b=RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(l).resolve_type_names)
sites=[]
rows=DATA.map do |line|
  path,sha,owner=line.split
  tree=Prism.parse(pin("#{app}/#{path}",sha))
  raise unless tree.success?
  ns=[tree.value]
  ns.each{|x|ns.concat(x.compact_child_nodes)}
  calls=ns.grep(Prism::CallNode)
  hits=calls.select{|x|x.name==:new && x.receiver&.slice==owner}
  raise path unless hits.one?
  n=hits.first
  site=JSON.generate([path,n.location.start_offset,"new",n.location.end_offset])
  raise unless audit["missing"].delete(site)
  args=n.arguments.arguments.map(&:slice)
  deps=[path,"source","dispatch","effective_rbs","owner:"+owner]
  actual=case owner
  when "ActiveModel::Name"
    raise unless args==["self"]
    %w[page picture section].each do |model|
      file="app/models/#{model}.rb"
      raise unless File.read("#{app}/#{file}").match?(/^  include Leafable$/)
      deps<<file
    end
    types
  when "ActiveSupport::MessageEncryptor"
    raise unless args.one? && n.arguments.arguments.first.name==:generate_key
    deps<<"generate_key"
    ["::String"]
  when "ActiveSupport::MessageVerifier"
    raise unless args==["secret","url_safe: true"]
    deps<<"generate_key"
    [b.build_singleton(RBS::TypeName.parse("::QrCodeLink")).methods.fetch(:secret).method_types.fetch(0).type.return_type.to_s]
  when "ActiveSupport::Logger"
    raise unless args==["log"] && calls.any?{|x|x.slice=="StringIO.new" && x.location.start_offset<n.location.start_offset}
    deps<<"owner:StringIO"
    ["::StringIO"]
  when "ActiveSupport::ParameterFilter"
    raise unless args==["Rails.application.config.filter_parameters"]
    file="config/initializers/filter_parameter_logging.rb"
    config=pin("#{app}/#{file}","6c27f1df065258d51e1bc993d45400c3e3a70382f27d9933a285c40ae868bf22")
    items=Prism.parse(config).value.statements.body.first.value.elements
    raise unless items.all?{|i|[:symbol_node,:regular_expression_node].include?(i.type)}
    deps.concat([file,"filter_defaults"])
    ["::Array[::String | ::Symbol | ::Regexp]"]
  end
  sites<<{site:site,deps:deps}
  klass="::"+owner
  ctor=b.build_singleton(RBS::TypeName.parse(klass)).methods.fetch(:new)
  raise unless bound(ctor,klass) && ctor.method_types.one? && !ctor.method_types.first.block
  fn=ctor.method_types.first.type
  raise unless fn.required_positionals.one? && fn.trailing_positionals.empty? && !n.block
  input=fn.required_positionals.first.type
  allowed=RBS::Types::Union===input ? input.types.map(&:to_s) : [input.to_s]
  {actual:actual,allowed:allowed,kwargs:args.size==2 ? [["url_safe","bool"]] : [],
   required:fn.required_keywords.map{|k,p|[k.to_s,p.type.to_s]},owner:klass,result:fn.return_type.to_s}
end
bad=rows.flat_map{|r|[r.merge(allowed:[]),r.merge(kwargs:[["extra","nil"]]),r.merge(result:"nil")]}
file="#{out}/rows.json"
File.write(file,JSON.generate(rows+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SingleProfile.lean",file)
raise [rows,log].inspect unless ok.success? && JSON.parse(log.lines.last)==[true]*6+[false]*18
audit["entries"].concat(sites)
file="#{out}/partition.json"
File.write(file,JSON.generate([audit]))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SitePartition.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]
p [audit["entries"].size,audit["missing"].size]
__END__
app/models/leafable.rb 68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903 ActiveModel::Name
app/models/oauth/refresh_token/rotation.rb d8ed546800a5baf5c32cbaca3cb38c2d71d819384476336affe0bba148a84f70 ActiveSupport::MessageEncryptor
app/models/qr_code_link.rb 189228f7e5172129c3e739c3ad7c5a74ecb468647a6956f16c57143909deaec9 ActiveSupport::MessageVerifier
test/initializers/filter_parameter_logging_test.rb ef69db7f4cca9af333e43eb7b899916df438754b7b21547e5a9813acd64f5691 ActiveSupport::ParameterFilter
test/models/embed_provider_test.rb 17b5acbdf8d7b8e99f4ea9f1205c9c5a642b4e771e9789a801ab20c4f79d167d ActiveSupport::Logger
test/models/oauth/client/metadata_document_test.rb fc768536cec382514aa36efcb1b17ec7016c602f44d089d17313b0e3105fd5e2 ActiveSupport::Logger
