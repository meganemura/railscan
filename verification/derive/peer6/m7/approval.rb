require_relative "correspond"
require "open3"
root,ir,table,out=ARGV
def pin(path,sha)
  src=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(src)==sha
  src
end
rows=JSON.parse(pin(ir,"5b6d348f333c005037c413daa13caffbe20cc5e2cee245af52fca897a357371a"))
base=pin(table,"103fb65c55875c58cab7edd40a4c81d9dd0c57a11a5d5fe4d1a058e1a12c5206").lines
files={
  "app/models/oauth/device_grant.rb"=>"8a675c2866ee162a4eead75d3d22d315e3bb05ba8804fbb75a9ee5b812b3fa52",
  "app/models/oauth/device_grant/redemption.rb"=>"2c522894ff48067a632a0cfd52544a94106d92c0f47a4b3d43080f6d2ade4395",
  "app/controllers/oauth/tokens_controller.rb"=>"4c152a7a555e9fdc18c2366db484480beb16b0bfe7f5157713b0dd256bbe7a76",
  "app/controllers/oauth/device_verifications_controller.rb"=>"0acfd17c466c9560f8c0040fc144068267e804123c801b9e400a102287177984"
}
files.each{|path,sha|pin(File.join(root,path),sha)}
class ApprovalReplay < Replay
  def match(n,e)
    if Prism::IntegerNode===n
      raise unless e.fetch("node").fetch_values("op","arg","xs")==["int",n.value.to_s,[]]
    elsif Prism::CallNode===n && n.attribute_write?
      op,k,xs=e.fetch("node").fetch_values("op","arg","xs")
      raise unless op=="setter" && xs.size==2 && !n.safe_navigation? && !n.block && n.arguments.arguments.one?
      site(n,k,n.name)
      match(n.receiver,xs.first)
      match(n.arguments.arguments.first,xs.last)
    else
      super
    end
  end
end
edges=%w[approve! judge_poll! judge_approval_code! approval_code_matches? normalize_code]
hits=[]
defs={}
Dir.glob("#{root}/app/**/*.rb").sort.each do |path|
  tree=Prism.parse(File.binread(path))
  raise path unless tree.success?
  stack=[tree.value]
  until stack.empty?
    n=stack.pop
    if Prism::CallNode===n && edges.include?(n.name.to_s)
      rel=path.delete_prefix("#{root}/")
      raise rel unless files.key?(rel)
      hits<<[n.name.to_s,rel,n.location.start_line,n.slice]
    elsif Prism::DefNode===n && path.end_with?("/app/models/oauth/device_grant.rb")
      defs[n.name.to_s]=n
    end
    stack.concat(n.compact_child_nodes)
  end
end
raise hits.inspect unless hits.map{|name,_,l,_|[name,l]}.sort==edges.zip([43,68,16,57,49]).push(["normalize_code",81]).sort
Dir.mkdir(out)
sites={}
input=%w[approve! approval_code_matches? normalize_code].map do |name|
  rs=rows.select{|r|r["owner"]=="Oauth::DeviceGrant" && r["name"]==name}
  raise unless rs.one?
  r=rs.first
  n=defs.fetch(name)
  raise unless r["sha"]==files.fetch(r["file"]) && [n.location.start_offset,n.location.end_offset]==r.fetch_values("start","stop")
  a=ApprovalReplay.new(r["sha"])
  a.match(n.body,r["ir"])
  sites[name]=a.keys
  r["ir"]
end
File.write("#{out}/ir.json",JSON.generate(input))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Approval.lean"),"#{out}/ir.json")
raise log unless ok.success? && log.lines.last.chomp=="bool bool ::String"
puts log
# Existing return rows 632/634 are reused, never counted twice.
raise unless [632,634].all?{|i|base[i-1].end_with?("\treturn\tnil\n")}
rules=[
  [ :session,"class ::Oauth::DeviceGrant","approve!", "(::User, ?admin_confirmed: bool) -> bool",
    {605=>"bool",606=>"bool",607=>"::User"} ],
  [ :protocol,"class ::Oauth::DeviceGrant","approval_code_matches?", "(::String) -> bool",
    {603=>"::String",604=>"bool"} ],
  [ :protocol,"class ::Oauth::DeviceGrant","self.normalize_code","(::String) -> ::String",
    {628=>"::String",629=>"::String"} ],
  [ :protocol,"module ::Oauth::DeviceGrant::Redemption","private judge_approval_code!", "(::String) -> nil",
    {631=>"::String"} ],
  [ :protocol,"module ::Oauth::DeviceGrant::Redemption","judge_poll!", "(?approval_code: ::String?) -> nil",
    {633=>"::String?"} ]
]
File.write("#{out}/ledger.json",JSON.pretty_generate({files:files,edges:hits,sites:sites,rules:rules,
  common:["direct calls complete, standard dispatch and keyword binding","Prism lowering and lexical ownership","normal equality and present?/secure_compare boolean, upcase string"],
  session:["signed-in callback dominates update, Current.user User at call","comparison or false default"],
  protocol:["approval_code absent or String, presence preserves value or nil","is_a? String and present? guard","unchanged locals",632,634]}))
[true,false].product([true,false]).each do |session,protocol|
  active=rules.select{|group,*_|group==:protocol ? protocol : session}
  slots=base.dup
  file=active.map do |_,owner,name,ty,adds|
    adds.each do |i,t|
      old=slots.fetch(i-1)
      raise unless old.end_with?("\tuntyped\n") && old.split("\t")[2]==name.split.last.delete_prefix("self.")
      slots[i-1]=old.sub(/untyped$/,t)
    end
    vis=name.start_with?("private ") ? "private " : ""
    "#{owner}\n  #{vis}def #{name.split.last}: #{ty}\nend\n"
  end.join
  path="#{out}/session-#{session}-protocol-#{protocol}"
  File.write("#{path}.rbs",file)
  parsed=RBS::Parser.parse_signature(File.read("#{path}.rbs")).last
  raise unless parsed.size==active.size
  parsed.zip(active).each do |d,(_,owner,name,sig,_)|
    m=d.members.first
    raise unless d.members.one? && d.name.to_s==owner.split.last && m.name.to_s==name.split.last.delete_prefix("self.") &&
      (m.kind==:singleton)==name.start_with?("self.") && (m.visibility==:private)==name.start_with?("private ") &&
      m.overloads.one? && m.overloads.first.method_type==RBS::Parser.parse_method_type(sig)
  end
  File.write("#{path}.tsv",slots.join)
  data=slots.drop(1).map{|l|l.chomp.split("\t")}
  p [session,protocol,data.count{|r|r.last!="untyped"},data.group_by{|r|r.take(3)}.values.map{|g|g.map{|x|x.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
end
