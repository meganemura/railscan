require_relative "cache_store_paths"

module FinderGuard
  extend self
  def path(fn)
    return unless Prism::StatementsNode===fn.body && fn.body.body.size==4
    first,fallback,guard,out=fn.body.body
    return unless Prism::LocalVariableWriteNode===first && AssociationGuard.call(first.value,:find_by)
    return unless Prism::LocalVariableReadNode===out && first.name==out.name
    return unless [guard,fallback].all? { Prism::IfNode===_1 && !_1.subsequent && _1.statements&.body&.size==1 }
    flag=fallback.predicate
    return unless Prism::CallNode===flag && flag.safe_navigation? && Prism::InstanceVariableReadNode===flag.receiver
    alt=fallback.statements.body.first
    return unless Prism::LocalVariableOrWriteNode===alt && alt.name==first.name && AssociationGuard.call(alt.value,:find)
    pred=guard.predicate
    return unless Prism::AndNode===pred && Prism::InstanceVariableReadNode===pred.left &&
      flag.receiver.name==pred.left.name && Prism::LocalVariableReadNode===pred.right && pred.right.name==first.name
    writer=guard.statements.body.first
    return unless Prism::CallNode===writer && writer.attribute_write? && Prism::LocalVariableReadNode===writer.receiver &&
      writer.receiver.name==first.name && !writer.block
    return if fn.breadth_first_search do |n|
      Prism::ReturnNode===n || Prism::BlockNode===n ||
        (n.respond_to?(:name) && n.name==first.name && !n.equal?(first) && !n.equal?(alt) && !(Prism::LocalVariableReadNode===n)) ||
        (n.respond_to?(:name) && n.name==pred.left.name && !(Prism::InstanceVariableReadNode===n))
    end
    [first.value,alt.value,writer,flag]
  end

  def run(root,ledger,table,facts)
    plans=[]
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      next unless rows.any? { _1["site"].last=="find" } && rows.any? { _1["site"].last=="find_by" }
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless rows.all? { _1["site"][1]==sha }
      tree=Prism.parse(src)
      raise path unless tree.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      tree.value.statements.body.grep(Prism::ModuleNode).each do |mod|
        next unless mod.body
        owner=mod.constant_path.slice
        defs=mod.body.body.grep(Prism::DefNode)
        defs.each do |fn|
          key=["::"+owner,false,fn.name.to_s]
          next if fn.receiver || !table[key] || table[key]["result"]
          a,b,w,flag=path(fn)
          next unless a
          row=CachePaths.lookup(index,a)
          next unless row && row["candidates"].size==1 && row["hold"].empty?
          model=row["candidates"].first.delete_suffix("::ActiveRecord_Relation#find_by")
          next unless facts["models"].any? { "::"+_1["name"]==model && _1["primary_key"].is_a?(String) }
          alt=CachePaths.direct(index,b,model+"::ActiveRecord_Relation#find")
          setter=CachePaths.direct(index,w,model+"#"+w.name.to_s)
          next unless alt && setter
          callers=ledger["rows"].select { _1["candidates"].include?(key.first+"#"+key.last) }
          hosts=facts["namespaces"].select { _1["includes"].include?(owner) }.map { "::"+_1["name"] }
          callbacks=facts["controllers"].filter_map do |controller|
            next unless hosts.include?(controller["name"])
            seq=controller["callbacks"]
            matches=seq.each_index.select { |i| defs.any? { |d| d.name.to_s==seq[i]["method"] &&
              AssociationGuard.nodes(d,Prism::CallNode).any? { |c| !c.receiver && c.name==fn.name } } }
            [controller["name"],matches,seq] unless matches.empty?
          end
          ids=["stable:"+flag.receiver.slice,"truthy:"+flag.slice,"Array missing:"+w.name.to_s,
            row["candidates"].first,alt["candidates"].first,"dispatch:"+owner]
          plans << {key:,type:model+"?",ids:,hosts:,callbacks:,callers:,edges:[row,alt,setter],
            exceptional:"array reaches mandatory writer; no normal return",fallback:flag.slice}
        end
      end
    end
    plans
  end
end
if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=FinderGuard.run(root,ledger,table,JSON.parse(File.read(boot)))
  edits=[]
  plans.each do |p|
    next if p[:ids].include?(ENV["REVOKE"])
    next unless ENV["STABLE_FLAG"]=="1"
    edits << [p[:key],p[:param],p[:type]]
  end
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,edits:,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["ordinary single PK find_by returns model or nil; find returns model or ordinary Array or raises",
      "truthy safe navigation predicate implies truthy receiver, unchanged through subsequent guard",
      "ordinary Array lacks writer including method_missing and singleton paths, no hidden local rebinding, callback list is evidence not coverage"]}))
  p edits
end
