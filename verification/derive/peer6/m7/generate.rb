require_relative "correspond"
require "open3"
root,ir,dir=ARGV
raise unless Digest::SHA256.file(ir).hexdigest=="5b6d348f333c005037c413daa13caffbe20cc5e2cee245af52fca897a357371a"
rows=JSON.parse(File.read(ir)).select{|r|r["owner"]=="Oauth::DeviceGrant" && r["name"]=="generate_code"}
raise unless rows.one? && rows.first["params"].empty?
row=rows.first
src=File.binread(File.join(root,row.fetch("file")))
raise unless Digest::SHA256.hexdigest(src)==row["sha"]
tree=Prism.parse(src)
raise unless tree.success?
klass=tree.value.statements.body.first
raise unless klass.constant_path.slice==row["owner"]
singleton=klass.body.body.find{|n|Prism::SingletonClassNode===n && Prism::SelfNode===n.expression}
method=singleton.body.body.find{|n|Prism::DefNode===n && n.name==:generate_code}
raise unless !method.parameters && [method.location.start_offset,method.location.end_offset]==row.fetch_values("start","stop")
class JoinMapReplay < Replay
  def match(n,e)
    return super unless Prism::CallNode===n && n.name==:map && Prism::BlockNode===n.block
    raise if n.safe_navigation? || n.arguments || n.block.parameters
    op,key,xs=e.fetch("node").fetch_values("op","arg","xs")
    raise unless op=="map" && xs.size==3 && xs[1]=={"node"=>{"op"=>"bind","arg"=>"","xs"=>[]}}
    site(n,key,"map")
    match(n.receiver,xs[0])
    match(n.block.body,xs[2])
  end
end
audit=JoinMapReplay.new(row["sha"])
audit.match(method.body,row["ir"])
File.write("#{dir}/generate.json",JSON.generate(row["ir"]))
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"Generate.lean"),"#{dir}/generate.json")
raise log unless status.success? && log.lines.last.chomp=="::String"
puts log
ledger=JSON.parse(File.read("#{dir}/ledger.json"))
pair=ledger.fetch("pairs").find{|p|p["name"]=="raw_approval_code"}
raise unless pair["sources"].one? && pair["sources"].first["dependency"]=="generate_code"
pair["sources"].first["requires"]=[627]
ledger["producer"]={site:row.slice("file","sha","start","stop"),keys:audit.keys,
  requires:["map on finite times stream", "normal Array#join", "producer dispatch and unchanged assigned value"]}
File.write("#{dir}/combined.json",JSON.pretty_generate(ledger))
slots=File.readlines("#{dir}/envelopes.tsv")
raise unless slots[626].chomp.split("\t")==%w[::Oauth::DeviceGrant true generate_code return untyped]
slots[626]=slots[626].sub(/untyped$/,"::String")
file=File.read("#{dir}/delta.rbs")+"class ::Oauth::DeviceGrant\n  def self.generate_code: () -> ::String\nend\n"
File.write("#{dir}/combined.rbs",file)
m=RBS::Parser.parse_signature(File.read("#{dir}/combined.rbs")).last.last.members.first
raise unless m.kind==:singleton && m.name==:generate_code && m.overloads.one? && m.overloads.first.method_type.to_s=="() -> ::String"
File.write("#{dir}/combined.tsv",slots.join)
