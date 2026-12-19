require_relative "cache_store_paths"

root,index,proof,params,out=ARGV
ledger,reader,constructor=[index,proof,params].map { JSON.parse(File.read(_1)) }
raise unless reader["boot"]==ledger["boot"] && constructor["boot"]==ledger["boot"]
raise unless constructor["inputs"].last==Digest::SHA256.file(proof).hexdigest
sites=[]
constructor["plans"].each do |p|
  key,name,type=p["change"]
  next unless constructor["changes"].include?(p["change"])
  origin=reader["plans"].find { _1["paths"] && _1["key"].first==key.first }
  next unless origin && reader["changes"].any? { _1.first==origin["key"] }
  raise unless origin["paths"].map { _1["edge"]["site"] }==p["entries"].map { _1["site"] }
  ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
    next unless origin["ids"].include?(rows.first["site"][1])
    src=File.read("#{root}/#{path}")
    raise unless rows.all? { _1["site"][1]==Digest::SHA256.hexdigest(src) }
    tree=Prism.parse(src)
    raise unless tree.success?
    cl=tree.value.statements.body.grep(Prism::ClassNode).find { "::"+_1.constant_path.slice==key.first }
    next unless cl
    fn=cl.body.body.grep(Prism::DefNode).find { !_1.receiver && _1.name.to_s==key.last }
    next unless fn && fn.parameters.requireds.first.name.to_s==name
    calls=rows.group_by { |r| _,_,a,b,n=r["site"]; [a["line"],a["column"],b["line"],b["column"],n] }
    AssociationGuard.nodes(fn,Prism::CallNode).each do |call|
      next unless AssociationGuard.call(call,:[]) && Prism::LocalVariableReadNode===call.receiver && call.receiver.name.to_s==name
      edge=CachePaths.lookup(calls,call)
      next unless edge && edge["receiver"]==type && edge["candidates"].sort==["::ActionController::Parameters#[]","::Hash#[]"]
      args=call.arguments.arguments
      next unless args.one? && Prism::SymbolNode===args.first
      field=args.first.unescaped
      branches=origin["paths"].map do |entry|
        if entry["literal"]
          literal=Prism.parse(entry["literal"]).value.statements.body.first
          raise unless Prism::HashNode===literal && literal.elements.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key && Prism::IntegerNode===_1.value }
          hit=literal.elements.reverse.find { _1.key.unescaped==field }
          {from:entry["edge"]["site"],candidate:"::Hash#[]",result:hit ? hit.value.value.to_s : "nil"}
        else
          {from:entry["edge"]["site"],candidate:"::ActionController::Parameters#[]",result:entry["keys"].include?(field) ? origin["type"] : "nil"}
        end
      end
      joined=branches.map { _1[:result] }.uniq
      joined.delete("nil") if joined.include?(origin["type"]) && origin["type"].end_with?(" | nil)")
      ids=(p["ids"]+["permit.keys"]+(joined.include?(origin["type"]) ? ["permit.scalars"] : [])+branches.map { _1[:candidate] }+["permit_key:"+field]).uniq
      sites << {field:,edge:,branches:,ids:,result:ids.include?(ENV["REVOKE"]) ? nil : joined.join(" | ")}
    end
  end
end
File.write(out,JSON.pretty_generate({sites:,verified:false,rename:false,boot:ledger["boot"],
  inputs:[index,proof,params].map { Digest::SHA256.file(_1).hexdigest },
  assumptions:reader["assumptions"]+constructor["assumptions"]+["no key mutation or rebinding before each read; ordinary Hash default nil"]}))
p sites.group_by { _1[:field] }.transform_values { |g| [g.size,g.count { _1[:result] },g.first[:branches].map { _1[:result] }] }
