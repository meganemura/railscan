require_relative "forward_catalog"
base,edges,core,out=ARGV
pin("#{base}/certificate.json","19f5e94a7d809bc0b99fb9de42550747a151afd0b464583b1624b7647422925b")
all=JSON.parse(pin(edges,"b2e66bafe1dd90fb2dad4ffdd425725781b9ced1c88d935ee62eb1eb96a2e95b")).first(20)
b,map=builder(base)
map.merge!(b.env.interface_decls.keys.to_h{|k|[k.to_s,k]})
def atoms(ty)
  case ty
  when RBS::Types::Optional
    atoms(ty.type)+["nil"]
  when RBS::Types::ClassInstance
    raise unless ty.args.empty?
    [ty.name.to_s]
  when RBS::Types::Bases::Bool
    ["bool"]
  else
    raise ty.inspect
  end
end
read=lambda do |owner,name,wrapper|
  type=map.fetch(owner)
  d=owner.end_with?("::_Record","::_Unsaved") ? b.build_interface(type) : b.build_instance(type)
  m=d.methods.fetch(name.to_sym)
  raise owner unless m.defined_in.to_s==(owner=="::Leaf" ? "::Leaf::_Record" : owner) && m.method_types.one?
  mt=m.method_types.first
  raise mt.to_s unless mt.to_s.start_with?(wrapper ? "(*bot, **bot) " : "() ")
  atoms(mt.type.return_type)
end
rows=all.drop(11).map do |e|
  owner,kind,name=e.fetch("label").split(".")
  raise unless kind=="false"
  names=e["targets"].map{|t|t["name"]}
  outputs=names.map do |target|
    if target=="API: Leaf#title"
      raise unless name=="title"
      %w[::Leaf::_Record ::Leaf::_Unsaved].flat_map{|k|read.call(k,name,false)}.uniq
    else
      k,n=target.split("#")
      raise unless n==name
      read.call(k,n,false)
    end
  end
  {edge:e,names:names,outputs:outputs,result:read.call(owner,name,true)}
end
bad=rows.flat_map{|r|[r.merge(names:[]),r.merge(outputs:[]),r.merge(outputs:r[:outputs]+[["nil"]]),
  r.merge(result:r[:result]-[r[:result].last]),r.merge(outputs:r[:outputs].map{|xs|xs+["Other"]})]}
Dir.mkdir(out)
path="#{out}/rows.json"
File.write(path,JSON.generate(rows+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(core)},"lean","--run","#{__dir__}/FrameContract.lean",path)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*rows.size+[false]*bad.size
p [rows.size,rows.sum{|r|r[:names].size},bad.size]
