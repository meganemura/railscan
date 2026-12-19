require "digest"
require "json"
require "prism"
require "rbs"
root,ir,table,out=ARGV
raise unless Digest::SHA256.file(ir).hexdigest=="5b6d348f333c005037c413daa13caffbe20cc5e2cee245af52fca897a357371a"
raise unless Digest::SHA256.file(table).hexdigest=="48da57600ed1f7a346a5d8e2a1d8f479ade8dd63444ce560bb597c66d71f8ba3"
rows=JSON.parse(File.read(ir)).group_by{|r|["::"+r["owner"],r["singleton"].to_s,r["name"]]}
slots=File.readlines(table,chomp:true).map{|x|x.split("\t")}
offers={}
slots.each_with_index do |(o,s,m,k,t),i|
  next unless [s,k,t]==%w[false return untyped]
  hits=rows[[o,s,m]]
  next unless hits&.one?
  r=hits.first
  next unless r["ir"] && r["params"].empty?
  src=File.binread(File.join(root,r.fetch("file")))
  raise unless Digest::SHA256.hexdigest(src)==r["sha"]
  tree=Prism.parse(src)
  raise unless tree.success?
  visit=lambda do |body,owner,kind|
    vis="public"
    body.each do |n|
      case n
      when Prism::ClassNode,Prism::ModuleNode
        path=n.constant_path.slice
        visit.call(n.body&.body||[],path.start_with?("::") ? path : "#{owner}::#{path}",Prism::ClassNode===n ? "class" : "module")
      when Prism::CallNode
        vis=n.name.to_s if !n.receiver && !n.arguments && [:private,:public,:protected].include?(n.name)
      when Prism::DefNode
        next unless owner==o && n.location.start_offset==r["start"] && n.location.end_offset==r["stop"]
        next if n.receiver || n.parameters || n.name.to_s!=m || vis=="protected"
        offers[i+1]={line:i+1,expr:r["ir"],ty:"",kind:kind,visibility:vis,source:r.slice("file","sha","start","stop")}
      end
    end
  end
  visit.call(tree.value.statements.body,"",nil)
end
File.write("#{out}/inputs.json",JSON.generate(offers.values.map{_1.slice(:line,:expr,:ty)}))
require "open3"
work=File.absolute_path(out)
script=File.join(__dir__,"Scalar.lean")
log,status=Open3.capture2e({"LEAN_PATH"=>File.absolute_path(ARGV.fetch(4))},"lean","-DmaxHeartbeats=1800000","--run",script,"#{work}/inputs.json")
raise log unless status.success?
use=log.lines.grep(/^\[/).map{|line|JSON.parse(line)}
raise unless use.map(&:first)==[110,116,117,189,369,379,426,450,453,757,774,775,908,925]
cut=ARGV.fetch(5)
raise unless Digest::SHA256.file(cut).hexdigest=="89870e8a3e3acd654fcc2ede50ebd8651976922d865ce5987486b5a99d117fdb"
after=File.readlines(cut,chomp:true).map{|x|x.split("\t")}
extra=[]
if ARGV[6]=="--nullable"
  ARGV.delete_at(6)
  log,status=Open3.capture2e({"LEAN_PATH"=>File.absolute_path(ARGV.fetch(4))},"lean","--run",File.join(__dir__,"Nullable.lean"),"#{work}/inputs.json")
  raise log unless status.success?
  extra=log.lines.grep(/^\[/).map{|line|JSON.parse(line)}
  raise unless extra.map(&:first)==[104,183,533,793,927]
  raise unless after[928]==["::Users::ProfilesController","false","render_errors","return","true | ::String"]
  raise unless after[567]==["::Oauth::Client::MetadataDocument","false","metadata_document_host","return","::String | nil"]
  use.concat(extra)
end
deps={927=>[928,929],533=>[568]}
held=ARGV.drop(6).grep(/\Aslot:/).map{|k|Integer(k.delete_prefix("slot:"))}
raise unless (held-deps.values.flatten).empty? && (held.empty? || !extra.empty?)
revoked=ARGV.drop(6).reject{|k|k.start_with?("slot:")}
raise unless (revoked-use.flat_map{|_,(_,sites)|sites}).empty?
use.reject!{|i,(_,sites)|!(deps.fetch(i,[]) & held).empty? || !(sites & revoked).empty?}
decls={}
records=[]
use.each do |i,(ty,sites)|
  entry=offers.fetch(i)
  o,s,m,k,t=slots.fetch(i-1)
  raise unless after[i-1]==slots[i-1] && sites.any? && sites.all?{|key| key.start_with?(entry[:source]["sha"]+":")}
  after[i-1][-1]=ty
  vis=entry[:visibility]=="private" ? "private " : ""
  rendered=ty.include?("|") ? "(#{ty})" : ty
  decls[i]="#{entry[:kind]} #{o}\n  #{vis}def #{m}: () -> #{rendered}\nend\n"
  rule=extra.assoc(i) ? "Nullable.API (nominal membership, scalar and array find, nullable dispatch)" : "Scalar.API"
  records << entry.merge(ty:ty,sites:sites,requires:deps.fetch(i,[]),conditional:true,assumes:"Prism, lexical owner and visibility, peer IR, #{rule} at all listed sites for every state and dispatch, RBS decoding")
end
File.write("#{out}/ledger.json",JSON.pretty_generate(records))
path="#{out}/delta.rbs"
File.write(path,decls.values.join)
parsed=RBS::Parser.parse_signature(File.read(path)).last
raise unless parsed.size==use.size
parsed.zip(use).each do |decl,(i,(ty,_))|
  entry=offers.fetch(i)
  raise unless decl.members.one? && decl.class.name.split("::").last.downcase==entry[:kind]
  m=decl.members.first
  raise unless m.kind==:instance && m.overloads.one? && (m.visibility||:public).to_s==entry[:visibility]
  o,_,name=slots[i-1]
  raise unless decl.name.to_s==o && m.name.to_s==name && m.overloads.first.method_type==RBS::Parser.parse_method_type("() -> (#{ty})")
end
File.write("#{out}/slots.tsv",after.map{|r|r.join("\t")+"\n"}.join)
def counts(tab)
  a=tab.drop(1)
  groups=a.group_by{|r|r.take(3)}
  [a.count{|r|r.last!="untyped"},a.size,groups.size,groups.values.map{|rs|rs.map{|r|r.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :complete}}.tally]
end
p [counts(slots),counts(after)]
