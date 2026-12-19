require_relative "forward_catalog"
require "prism"
app,root,inventory,out=ARGV
other=JSON.parse(pin(inventory,"b6e23bbb52138fa34f16664b8afdf99bc61dab42eed05261e12aa147f036e2a1")).last
sites=DATA.map do |line|
  digest,path,expr=line.strip.split(" ",3)
  tree=Prism.parse(pin("#{app}/#{path}",digest))
  raise unless tree.success?
  ns=[tree.value]
  ns.each{|x|ns.concat(x.compact_child_nodes)}
  hits=ns.grep(Prism::CallNode).select{|x|x.name==:new && x.slice==expr}
  raise unless hits.one?
  row=[path,hits.first.location.start_offset,"new"]
  raise unless other.include?(row)
  row
end
b,map=builder(root)
owner="::QrCodeLink"
id=map.fetch(owner)
i=b.build_instance(id)
s=b.build_singleton(id)
helper=b.build_instance(map.fetch("::InvitationsHelper")).methods.fetch(:qr_code_image)
raise unless helper.method_types.map{|m|m.type.required_positionals.first.type.to_s}==["::String"]
raise unless s.methods.fetch(:from_signed).method_types.map{|m|m.type.return_type.to_s}==[owner]
reader=i.methods.fetch(:url)
ctor=s.methods.fetch(:new)
raise unless reader.accessibility==:public && ctor.accessibility==:public
c={ctor:ctor.method_types.map(&:to_s),reader:reader.method_types.map(&:to_s)}
bad=[c.merge(ctor:[]),c.merge(reader:[]),c.merge(reader:c[:reader]*2)]
Dir.mkdir(out)
File.write("#{out}/sites.json",JSON.generate(sites))
file="#{out}/contracts.json"
File.write(file,JSON.generate([c]+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/SignedInput.lean",file)
raise [c,log].inspect unless ok.success? && JSON.parse(log.lines.last)==[true]+[false]*3
p c
__END__
189228f7e5172129c3e739c3ad7c5a74ecb468647a6956f16c57143909deaec9 app/models/qr_code_link.rb new verifier.verify(signed, purpose: :qr_code)
cd97cd7518f51bb476dc2d6412b7a66139eddf0a972618885f4c5416b133b87d app/helpers/invitations_helper.rb QrCodeLink.new(url)
5247ab27487da13a9b93d1a73b20b63c7a5b144d98deea9de6bc1e729280b479 test/models/qr_code_link_test.rb QrCodeLink.new "https://example.com"
