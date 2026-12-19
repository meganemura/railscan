require_relative "correspond"
require "open3"
root,rows,previous,out=ARGV
raise unless Digest::SHA256.file(rows).hexdigest=="5b6d348f333c005037c413daa13caffbe20cc5e2cee245af52fca897a357371a"
raise unless Digest::SHA256.file(previous).hexdigest=="d6b537df06c89cae4d9bd4668247a8c619b740569904146a56a2933678ceff22"
Dir.mkdir(out)
defs=JSON.parse(File.read(rows))
slots=File.readlines(previous,chomp:true).map{|l|l.split("\t")}
owner="::Oauth::Scoped::ClassMethods"
inputs=[]
ledger=[]
file="module #{owner}\n"
%w[without_admin grantable_scope].each do |name|
  hits=defs.select{|r|r["owner"]=="Oauth::Scoped" && !r["singleton"] && r["name"]==name}
  raise unless hits.one?
  r=hits.first
  src=File.binread(File.join(root,r.fetch("file")))
  raise unless Digest::SHA256.hexdigest(src)==r["sha"]
  ast=Prism.parse(src)
  raise unless ast.success?
  mod=ast.value.statements.body.fetch(0)
  raise unless Prism::ModuleNode===mod && mod.constant_path.slice=="Oauth::Scoped"
  parts=mod.body.body
  raise unless parts.any?{|x|x.slice=="extend ActiveSupport::Concern"} &&
    parts.any?{|x|x.slice=='FULL = "read write"'}
  block=parts.find{|x|Prism::CallNode===x && x.name==:class_methods && !x.receiver}
  n=block.block.body.body.find{|x|Prism::DefNode===x && x.name.to_s==name}
  kw=name=="grantable_scope"
  raise unless !n.receiver && n.parameters.slice==(kw ? "scope, user:, admin_confirmed:" : "scope")
  raise unless [n.location.start_offset,n.location.end_offset]==r.fetch_values("start","stop")
  audit=Replay.new(r["sha"])
  audit.match(n.body,r.fetch("ir"))
  inputs<<r["ir"]
  rest=kw ? ", user: ::User?, admin_confirmed: bool" : ""
  branches=["::String","::String?"].map{|ty|"(#{ty}#{rest}) -> #{ty}"}
  file<<"  def #{name}: #{branches.join("\n    | ")}\n"
  ledger<<{name:name,source:r.slice("file","sha","start","stop"),sites:audit.keys,branches:branches,
    assumes:["Concern owner", "FULL constant resolves to String", "scope bound to argument", "ordinary callers use String or nil", *("Current.user is User or nil" if kw), *("confirmation comparison or default boolean" if kw)]}
end
file<<"end\n"
File.write("#{out}/pair.json",JSON.generate(inputs))
File.write("#{out}/pair.rbs",file)
File.write("#{out}/pair-ledger.json",JSON.pretty_generate(ledger))
decls=RBS::Parser.parse_signature(File.read("#{out}/pair.rbs")).last
raise unless decls.one? && decls.first.name.to_s==owner && decls.first.members.length==2
decls.first.members.zip(ledger).each do |m,row|
  raise unless m.name.to_s==row[:name] && !m.overloading? && m.overloads.map(&:method_type)==row[:branches].map{|b|RBS::Parser.parse_method_type(b)}
  # A slot lists an envelope; keep the exact relation in the RBS and ledger.
  types={"scope"=>"::String?","return"=>"::String?"}
  types.merge!("user"=>"::User?","admin_confirmed"=>"bool") if m.name==:grantable_scope
  types.each do |slot,ty|
    k=[owner,"false",m.name.to_s,slot,"untyped"]
    raise unless slots.count(k)==1
    slots.fetch(slots.index(k))[-1]=ty
  end
end
log,status=Open3.capture2e("lean","--run",File.join(__dir__,"Correlated.lean"),out)
raise log unless status.success?
puts log
File.write("#{out}/envelopes.tsv",slots.map{|r|r.join("\t")+"\n"}.join)
a=slots.drop(1)
p [a.size,a.count{|r|r.last!="untyped"},a.group_by{|r|r.take(3)}.values.map{|rs|rs.map{|r|r.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :complete}}.tally]
