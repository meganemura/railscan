require_relative "cache_store_paths"

module RecursiveRelation
  extend self
  def derive(fn,model,index)
    return unless Prism::StatementsNode===fn.body && (!fn.receiver || Prism::SelfNode===fn.receiver)
    owner="::"+model["name"]
    relation=owner+"::ActiveRecord_Relation"
    edges=[]
    ids=[owner+".none"]
    AssociationGuard.nodes(fn,Prism::ReturnNode).each do |ret|
      args=ret.arguments&.arguments
      return unless args&.one? && AssociationGuard.call(args.first,:none) && !args.first.arguments
      edge=CachePaths.direct(index,args.first,owner+".none")
      return unless edge && edge["original"]==relation
      edges << edge
    end
    body=fn.body.body.dup
    n=body.pop
    projection=nil
    chain=[]
    loop do
      if Prism::LocalVariableReadNode===n
        prev=body.pop
        return unless Prism::LocalVariableWriteNode===prev && prev.name==n.name
        n=prev.value
      end
      return unless Prism::CallNode===n && !n.safe_navigation? && !n.block
      edge=CachePaths.lookup(index,n)
      return unless edge
      edges << edge
      chain << n.name
      if n.name==:with_recursive && Prism::ConstantReadNode===n.receiver
        return unless "::"+n.receiver.slice==owner && edge["candidates"]==["::ActiveRecord::Querying#with_recursive"]
        ids << edge["candidates"].first
        break
      end
      if %i[with_recursive order from select].include?(n.name)
        return unless n.arguments && n.arguments.arguments.any?
        if n.name==:select
          args=n.arguments.arguments
          return unless args.all? { Prism::StringNode===_1 || Prism::SymbolNode===_1 }
          projection=args.first.unescaped if chain.one? && args.one?
        end
        ids << "relation."+n.name.to_s
      elsif model.fetch("scopes").include?(n.name.to_s) && !n.arguments
        ids << owner+".scope."+n.name.to_s
      else
        return
      end
      return unless edge["candidates"].empty? || edge["candidates"]==[relation+"#"+n.name.to_s]
      n=n.receiver
    end
    count=projection&.match(/\A(\w+)\.\*, count\(\*\) over \(partition by \1\.(\w+)\) as (\w+)\z/i)
    field=count && count[1]==model["table"] ? count[3] : nil
    {key:[owner,!!fn.receiver,fn.name.to_s],edges:,ids:ids.uniq,chain:chain.reverse,to:relation,
      projection:,count_alias:field,field_condition:"only materialized projected rows with unchanged select and integer COUNT decoding"}
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  table=data["methods"].to_h { [_1["key"],_1] }
  facts=JSON.parse(File.read(boot))
  rows=ledger["rows"].group_by { _1["site"].first }
  plans=[]
  facts["models"].each do |model|
    path=model["path"]
    next unless rows[path]&.any? { _1["site"].last=="with_recursive" }
    src=File.read("#{root}/#{path}")
    sha=Digest::SHA256.hexdigest(src)
    raise unless facts.dig("inputs","files",path)==sha && rows[path].all? { _1["site"][1]==sha }
    calls=rows[path].group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
    tree=Prism.parse(src)
    raise unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
      next unless cl.constant_path.slice==model["name"]
      cl.body.body.grep(Prism::DefNode).each do |fn|
        p=RecursiveRelation.derive(fn,model,calls)
        plans << p if p && table.dig(p[:key],"result")==false
      end
    end
  end
  changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { [_1[:key],nil,_1[:to]] }
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,changes)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
    index:Digest::SHA256.file(index).hexdigest,assumptions:["stable query dispatch, relation-preserving boot scopes and standard non-block query chain",
      "normal exits only, no additional nonlocal control, no guarantee of query success or nonempty rows"]}))
  p changes,plans.map { _1[:count_alias] }
end
