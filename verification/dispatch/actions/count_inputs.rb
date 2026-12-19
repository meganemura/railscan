require_relative "cache_store_paths"

module CountInputs
  extend self
  def file(root,path,rows)
    src=File.read("#{root}/#{path}")
    sha=Digest::SHA256.hexdigest(src)
    raise unless rows.all? { _1["site"][1]==sha }
    tree=Prism.parse(src)
    raise unless tree.success?
    [tree.value,rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }]
  end

  def origin(root,groups,edge,key)
    path=edge["site"].first
    tree,index=file(root,path,groups.fetch(path))
    cl=tree.statements.body.grep(Prism::ClassNode).find { |c| AssociationGuard.nodes(c,Prism::CallNode).any? { CachePaths.lookup(index,_1)==edge } }
    return unless cl
    ctor=AssociationGuard.nodes(cl,Prism::CallNode).find { CachePaths.lookup(index,_1)==edge }
    arg=ctor.arguments&.arguments&.first
    if Prism::HashNode===arg
      return unless arg.elements.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key && Prism::IntegerNode===_1.value }
      return {edge:,literal:arg.slice}
    end
    return unless Prism::CallNode===arg && !arg.receiver && !arg.arguments && !arg.block
    helper=CachePaths.direct(index,arg,"::"+cl.constant_path.slice+"#"+arg.name.to_s)
    defs=cl.body.body.grep(Prism::DefNode).select { !_1.receiver && _1.name==arg.name }
    return unless helper && defs.one?
    permit=CachePaths.tail(defs.first)
    return unless AssociationGuard.call(permit,:permit) && permit.arguments
    keys=permit.arguments.arguments
    return unless keys.all? { Prism::SymbolNode===_1 && _1.unescaped!=key }
    api=CachePaths.lookup(index,permit)
    return unless api && api["candidates"]==["::ActionController::Parameters#permit"]
    {edge:,helper:,api:,keys:keys.map(&:unescaped),excluded:key}
  end

  def analyze(root,groups,cl,index,reader)
    slot=CachePaths.tail(reader)
    return unless Prism::InstanceVariableReadNode===slot
    writes=AssociationGuard.nodes(cl,Prism::InstanceVariableWriteNode).select { _1.name==slot.name }
    return unless writes.size>=2
    owner="::"+cl.constant_path.slice
    inputs=[]
    evidence=[]
    ids=[owner+"#"+reader.name.to_s,"stable:"+slot.name.to_s]
    writes.each do |w|
      v=w.value
      case v
      when Prism::IntegerNode then evidence << {literal:v.value}
      when Prism::OrNode
        c=v.left
        return unless AssociationGuard.call(c,:[]) && Prism::LocalVariableReadNode===c.receiver &&
          c.arguments.arguments.one? && Prism::SymbolNode===c.arguments.arguments.first && Prism::IntegerNode===v.right
        init=cl.body.body.grep(Prism::DefNode).find { _1.name==:initialize && !_1.receiver }
        return unless init && init.body.body.include?(w) && init.parameters.requireds.first.name==c.receiver.name
        entries=groups.values.flatten.select { _1["candidates"].include?(owner+".new") }
        return if entries.empty?
        inputs=entries.map { origin(root,groups,_1,c.arguments.arguments.first.unescaped) }
        return unless inputs.all?
        ids.concat(["closed:"+owner,"permit.keys"])
        evidence << {default:v.right.value}
      when Prism::CallNode
        return unless AssociationGuard.call(v,:count) && !v.arguments
        if Prism::InstanceVariableReadNode===v.receiver && v.receiver.name==slot.name
          next if evidence.any? { _1[:guarded]==AssociationGuard.span(w) }
          return
        end
        edge=CachePaths.lookup(index,v)
        return unless edge && edge["candidates"].one? && edge["candidates"].first.end_with?("::ActiveRecord_Relation#count")
        seq=AssociationGuard.nodes(cl,Prism::StatementsNode).find { _1.body.include?(w) }
        following=seq.body[seq.body.index(w)+1]
        name=slot.name
        if following&.slice=="#{name} = #{name}.count if #{name}.is_a? Hash"
          evidence << {edge:,guarded:AssociationGuard.span(following.statements.body.first)}
          ids << "normalized_hash_count"
        else
          evidence << {edge:,requires:"non-grouped synchronous count"}
          ids << "ungrouped:"+edge["candidates"].first
        end
      else return
      end
    end
    return if inputs.empty?
    {key:[owner,false,reader.name.to_s],inputs:,evidence:,ids:}
  end
end

root,prior,methods,index,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
raise unless data["boot"]==ledger["boot"]
groups=ledger["rows"].group_by { _1["site"].first }
table=data["methods"].to_h { [_1["key"],_1] }
plans=[]
groups.each do |path,rows|
  next unless rows.any? { _1["site"].last=="count" }
  tree,calls=CountInputs.file(root,path,rows)
  tree.statements.body.grep(Prism::ClassNode).each do |cl|
    next unless Prism::StatementsNode===cl.body
    owner="::"+cl.constant_path.slice
    defs=cl.body.body.grep(Prism::DefNode).select { !_1.receiver && table.dig([owner,false,_1.name.to_s],"result")==false }
    defs.each do |fn|
      p=CountInputs.analyze(root,groups,cl,calls,fn)
      next unless p
      plans << p
      defs.each do |consumer|
        next unless Prism::StatementsNode===consumer.body && consumer.body.body.size==3
        init,guard,last=consumer.body.body
        next unless Prism::LocalVariableWriteNode===init && AssociationGuard.call(init.value,:to_i)
        edge=CachePaths.direct(calls,init.value.receiver,owner+"#"+fn.name.to_s)
        next unless edge && Prism::IfNode===guard && !guard.subsequent && guard.statements.body.one?
        set=guard.statements.body.first
        next unless Prism::LocalVariableWriteNode===set && set.name==init.name
        bound=CachePaths.lookup(calls,set.value)
        next unless bound && bound["original"]=="::Integer" && bound["hold"].empty?
        div=AssociationGuard.nodes(last,Prism::CallNode).find { _1.name==:to_i }
        divisor=CachePaths.lookup(calls,div)
        next unless divisor && divisor["original"]=="::Integer" && last.slice=="((#{init.name} - 1) / #{div.slice}) + 1"
        plans << {key:[owner,false,consumer.name.to_s],edges:[edge,bound,divisor],dep:p[:key],ids:p[:ids]+["integer_division"]}
      end
    end
  end
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { [_1[:key],nil,"::Integer"] }
p changes
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
  index:Digest::SHA256.file(index).hexdigest,assumptions:["closed constructor and write sites, standard permit, stable reader and integer operations",
    "only after initialization and completed updates; no reentrant reads during normalization or other mutations"]}))
