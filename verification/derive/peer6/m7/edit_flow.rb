require_relative "correspond"
require "open3"
root,ir,table,out=ARGV
def pin(path,sha)
  s=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(s)==sha
  s
end
base=pin(table,"d3152e6be77f7ebbb14583a67508a9b2cf4135846938820a14a2e5da2df191e4").lines
rows=JSON.parse(pin(ir,"5b6d348f333c005037c413daa13caffbe20cc5e2cee245af52fca897a357371a"))
pins=DATA.readlines.to_h{|line|sha,path=line.split;[path,sha]}
pins.each{|p,sha|pin(File.join(root,p),sha)}
Dir.mkdir(out)
children=[]
edges=[]
Dir.glob("#{root}/app/**/*.rb").sort.each do |path|
  ast=Prism.parse(File.binread(path))
  raise path unless ast.success?
  stack=[ast.value]
  until stack.empty?
    n=stack.pop
    if Prism::ClassNode===n && n.superclass&.slice=="LeafablesController"
      children<<n.constant_path.slice
    elsif Prism::CallNode===n && %i[edit record_new_edit? will_change_leafable? update_without_recording_edit update_and_record_edit].include?(n.name)
      rel=path.delete_prefix("#{root}/")
      raise rel unless pins.key?(rel)
      edges<<[n.name.to_s,rel,n.location.start_line,n.slice]
    end
    stack.concat(n.compact_child_nodes)
  end
end
raise unless children.sort==%w[PagesController PicturesController SectionsController] &&
  edges.map{|e|e[2]}.sort==[13,14,16,18,22,40]
inputs=base.each_with_index.filter_map do |line,i|
  o,s,m,k,t=line.chomp.split("\t")
  next unless k=="return"
  rs=rows.select{|r|"::"+r["owner"]==o && r["name"]==m && r["singleton"].to_s==s}
  next unless rs.one? && rs.first["ir"]
  {line:i+1,ty:t,expr:rs.first["ir"]}
end
File.write("#{out}/input.json",JSON.generate(inputs))
def verify(checker,out)
  log,status=Open3.capture2e("lean","--run",File.join(__dir__,checker),"#{out}/input.json")
  raise log unless status.success? && !log.include?("sorryAx")
  puts log
  JSON.parse(log.lines.last)
end
params=verify("ParamsFlow.lean",out)
tx=verify("EditTxn.lean",out)
scoped=verify("ScopedTxn.lean",out)
raise unless scoped==[375]
raise unless params==[9,191,197,329,797,812,863,932,941] && tx==[378]
class EditReplay < Replay
  def match(n,e)
    if Prism::CallNode===n && n.name==:transaction && n.block
      op,key,xs=e.fetch("node").fetch_values("op","arg","xs")
      raise unless !n.receiver && !n.arguments && !n.block.parameters && xs.size==3
      local=n.block.body.body.grep(Prism::LocalVariableWriteNode).map{_1.name.to_s}
      binds=local.map{|x|{"node"=>{"op"=>"slot","arg"=>x,"xs"=>[]}}}
      raise unless op==(local.empty? ? "transaction" : "sendBlock") && xs[1]=={"node"=>{"op"=>"bind","arg"=>"","xs"=>binds}}
      site(n,key,n.name)
      match(:implicit,xs.first)
      match(n.block.body,xs.last)
    else
      super
    end
  end
end
facts={}
(params+tx+scoped).each do |i|
  owner,_,name=base[i-1].split("\t")
  r=rows.find{|v|"::"+v["owner"]==owner && !v["singleton"] && v["name"]==name}
  tree=Prism.parse(pin(File.join(root,r["file"]),r["sha"]))
  ds=definitions(tree.value).select{|o,n|o==owner && n.name.to_s==name}
  raise unless ds.one?
  n=ds.first.last
  raise unless [n.location.start_offset,n.location.end_offset]==r.fetch_values("start","stop")
  replay=EditReplay.new(r["sha"])
  replay.match(n.body,r["ir"])
  facts[i]=[r.slice("file","sha","start","stop"),replay.keys]
end
p_type="::ActionController::Parameters"
leaf="::Hash[::Symbol | ::String, ::String?]"
attrs="(#{p_type} | ::Hash[::Symbol, bot])"
default="{ title: ::String }"
rules=[
  [795,"() -> #{default}",{795=>default},[]],
  [416,"() -> #{default}",{416=>default},[:human]],
  [419,"() -> #{leaf}",{419=>leaf},[795,416,:title,:children]],
  [797,"() -> #{p_type}",{797=>p_type},[:permit]],
  [863,"() -> #{p_type}",{863=>p_type},[:permit,:defaults]],
  [420,"() -> #{p_type}",{420=>p_type},[797,812,863,:children]],
  [862,"() -> ::String?",{862=>"::String?"},[:title]],
  [381,"(#{attrs}) -> bool",{380=>attrs,381=>"bool"},[420,:direct,:selection]],
  [372,"(#{attrs}) -> bool",{371=>attrs,372=>"bool"},[381,369]],
  [378,"(#{leaf}, #{attrs}) -> true?",{376=>leaf,377=>attrs,378=>"true?"},[372,419,:update]],
  [375,"(#{leaf}, #{attrs}) -> true?",{373=>leaf,374=>attrs,375=>"true?"},[372,419,:update,:block]],
  [368,"(?leafable_params: #{attrs}, ?leaf_params: #{leaf}) -> true?",{366=>leaf,367=>attrs,368=>"true?"},[375,378]]
]
premises={children:"concrete children closed, base raises; Leafable#edit association distinct",
  permit:"normal permitted Rails dispatch; stable nominal membership",
  defaults:"Parameters#with_defaults preserves Parameters",
  human:"model_name.human normal String",title:"ordinary title absent, nil or string; Hash#merge and permitted to_hash",
  direct:"controller bindings and private call closure, omitted keyword defaults fresh empty hashes",
  selection:"selection block has no nonlocal exit, present? boolean",
  update:"update! normal true or rollback nil; transaction absorbs Rollback",
  block:"single local slot specializes to Rails transaction; not generic sendBlock"}
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,children:children,pins:pins,edges:edges,
  facts:facts,premises:premises,scope:"prior slots fixed, withdrawal only among additions"}))
[:all,*premises.keys].each do |cut|
  slots=base.dup
  active=[]
  rules.each do |i,sig,adds,deps|
    next unless deps.all?{|key|Integer===key ? !slots.fetch(key-1).end_with?("\tuntyped\n") : key!=cut}
    owner,side,name,slot=slots.fetch(i-1).split("\t")
    raise unless slot=="return" && side=="false"
    adds.each do |j,ty|
      line=slots.fetch(j-1)
      raise line unless line.split("\t").take(3)==[owner,side,name] && line.end_with?("\tuntyped\n")
      slots[j-1]=line.sub(/untyped$/,ty)
    end
    active<<[owner,name,sig,i==368 ? "" : "private ",owner=="::Leaf::Editable" ? "module" : "class"]
  end
  file=active.map{|o,m,s,v,k|"#{k} #{o}\n  #{v}def #{m}: #{s}\nend\n"}.join
  path="#{out}/#{cut}"
  File.write("#{path}.rbs",file)
  decls=RBS::Parser.parse_signature(File.read("#{path}.rbs")).last
  raise unless decls.size==active.size
  decls.zip(active).each do |d,(o,m,s,v,k)|
    member=d.members.first
    raise unless d.name.to_s==o && d.members.one? && member.name.to_s==m && member.kind==:instance &&
      (member.visibility==:private)==(v!="") && member.overloads.one? &&
      member.overloads.first.method_type==RBS::Parser.parse_method_type(s)
  end
  File.write("#{path}.tsv",slots.join)
  data=slots.drop(1).map{|l|l.chomp.split("\t")}
  p [cut,data.count{|r|r.last!="untyped"},data.group_by{|r|r.take(3)}.values.map{|g|g.map{|x|x.last=="untyped"}.uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
end
__END__
613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6  app/controllers/leafables_controller.rb
e46d0cbb0ac6a7dcee2547288eb2c41d2b8d651ca4390eb6298caf07eafef1c2  app/controllers/pages_controller.rb
2e589f689277e251406d2aa85d82da6923553a55134215e61d7fefadfdddee35  app/controllers/pictures_controller.rb
cb341299b15695b455670998da1228c02a0044eb6e345b4edf2c97e786e74dd8  app/controllers/sections_controller.rb
f4a1589e01e4eca54021c987a2d6801139aa61159fa5b07fb79861c91aa3e371  app/models/leaf/editable.rb
68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903  app/models/leafable.rb
