require_relative "forward_catalog"
root,contracts,out=ARGV
cs=JSON.parse(pin(contracts,"9dda6ddfa8c64958a7b84f6426ab83e2ce205421a15ab007cb70b044c46a01dc")).first(107)
b,map=builder(root)
interfaces=b.env.interface_decls.keys.to_h{|k|[k.to_s,k]}
fields=cs.flat_map{|r|r.fetch("domain")}.uniq.to_h do |owner|
  normal=b.build_instance(map.fetch(owner))
  projected=b.build_interface(interfaces.fetch(owner+"::_Unsaved"))
  rows=projected.methods.map do |name,m|
    n=normal.methods.fetch(name)
    [m,n].each{|meth|raise unless meth.method_types.one? && meth.method_types.first.to_s.start_with?("() -> ") && meth.accessibility==:public}
    ty=m.method_types.first.type.return_type
    raise unless RBS::Types::Optional===ty
    {owner:owner,name:name.to_s,base:n.method_types.first.type.return_type.to_s,projected:ty.type.to_s,optional:true}
  end
  raise if rows.empty?
  [owner,rows]
end
edges=cs.flat_map do |r|
  members=r["domain"].map{|k|fields.fetch(k)}
  names=members.map{|xs|xs.map{|x|x[:name]}}.reduce(:&)
  raise if names.empty?
  names.map do |name|
    cases=members.map{|xs|xs.find{|x|x[:name]==name}}
    raise unless cases.map{|x|x[:owner]}.sort==r["result"]
    {contract:r,name:name,cases:cases}
  end
end
bad=edges.flat_map do |e|
  cases=e[:cases]
  [e.merge(cases:cases.drop(1)),e.merge(name:"other")]+cases.each_index.flat_map do |i|
    [{projected:"Other"},{optional:false}].map do |change|
      e.merge(cases:cases.map.with_index{|c,j|i==j ? c.merge(change) : c})
    end
  end
end
Dir.mkdir(out)
file="#{out}/edges.json"
File.write(file,JSON.generate(edges+bad))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.expand_path(root)},"lean","--run","#{__dir__}/ReaderState.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
raise log unless JSON.parse(log.lines.last)==[true]*edges.size+[false]*bad.size
p [fields.size,fields.values.flatten.size,edges.size,edges.map{|e|e[:contract]["key"]}.uniq.size,bad.size]
