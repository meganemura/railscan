require_relative "cache_store_paths"
root,prior,methods,index,proof,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
source=JSON.parse(File.read(proof))
raise unless ledger["boot"]==data["boot"] && source["boot"]==data["boot"]
table=data["methods"].to_h { [_1["key"],_1] }
active=source["plans"].select { source["changes"].include?(_1["change"]) }
groups=ledger["rows"].group_by { _1["site"].first }
plans=[]
active.select { _1["selectors"] }.each do |result|
  key,_,type=result["change"]
  producer=active.find { _1["facts"] && _1["change"].first.first==key.first }
  param=active.find { _1["change"].first==key && _1["entries"] }
  next unless producer && param
  target=key.first+"."+key.last
  origins=[]
  readers=[]
  param["entries"].each do |entry|
    path,sha=entry["site"]
    src=File.read("#{root}/#{path}")
    raise unless sha==Digest::SHA256.hexdigest(src)
    calls=groups.fetch(path).group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
    tree=Prism.parse(src)
    raise unless tree.success?
    node=AssociationGuard.nodes(tree.value,Prism::CallNode).find { |n| CachePaths.direct(calls,n,target)&.fetch("site")==entry["site"] }
    raise unless node && node.arguments.arguments.one?
    arg=node.arguments.arguments.first
    scope=AssociationGuard.nodes(tree.value,Prism::DefNode).find { _1.location.start_offset<node.location.start_offset && _1.location.end_offset>node.location.end_offset }
    kind=case arg
    when Prism::LocalVariableReadNode then Prism::LocalVariableWriteNode
    when Prism::InstanceVariableReadNode then Prism::InstanceVariableWriteNode
    else raise "open input"
    end
    writes=AssociationGuard.nodes(scope,kind).select { _1.name==arg.name }
    raise unless writes.one? && scope.body.body.include?(writes.first) && writes.first.location.end_offset<node.location.start_offset
    value=CachePaths.direct(calls,writes.first.value,producer["change"].first.values_at(0,2).join("#"))
    raise unless value
    origins << {site:entry["site"],producer:value,variable:arg.name,span:AssociationGuard.span(writes.first)}
    next unless scope.name==:initialize
    cl=tree.value.statements.body.grep(Prism::ClassNode).find { _1.body&.body&.include?(scope) }
    next unless cl
    write=scope.body.body.grep(Prism::InstanceVariableWriteNode).find { _1.value==node }
    next unless write && AssociationGuard.nodes(cl,Prism::InstanceVariableWriteNode).count { _1.name==write.name }==1
    name=write.name.to_s.delete_prefix("@")
    dest=["::"+cl.constant_path.slice,false,name]
    next unless table.dig(dest,"result")==false
    declaration=cl.body.body.find { |n| AssociationGuard.call(n,:attr_reader) && n.arguments.arguments.any? { Prism::SymbolNode===_1 && _1.unescaped==name } }
    next unless CachePaths.direct(calls,declaration,"::Module#attr_reader")
    readers << {change:[dest,nil,type],ids:result["ids"]+["stable:"+dest.join("#")]}
  end
  plans << {origins:,readers:,selectors:result["selectors"],ids:result["ids"]}
end
changes=plans.flat_map { _1[:readers] }.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
p changes,plans.map { _1[:origins].size }
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
  inputs:[index,proof].map { Digest::SHA256.file(_1).hexdigest },assumptions:source["assumptions"]+["no intervening mutation, ordinary construction and stable reader"]}))
