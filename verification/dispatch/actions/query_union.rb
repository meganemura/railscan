require_relative "cache_store_paths"

module QueryUnion
  extend self
  def relations(edge)
    return unless edge
    members=edge["original"].delete_prefix("(").delete_suffix(")").split(" | ")
    members if members.all? { _1.match?(/\A::[A-Z]\w*::ActiveRecord_Relation\z/) }
  end

  def list(fn,calls,models)
    return unless Prism::StatementsNode===fn.body
    tail=fn.body.body.last
    return unless AssociationGuard.call(tail,:to_a) && !tail.arguments
    chain=[]
    while Prism::CallNode===tail && tail.receiver && !tail.block && !tail.safe_navigation?
      chain.unshift(tail)
      tail=tail.receiver
    end
    return unless Prism::LocalVariableReadNode===tail
    writes=AssociationGuard.nodes(fn,Prism::LocalVariableWriteNode).select { _1.name==tail.name }
    return unless writes.one? && writes.first==fn.body.body.first
    seed=CachePaths.lookup(calls,writes.first.value)
    types=relations(seed)
    return unless types&.one?
    model=types.first.delete_suffix("::ActiveRecord_Relation")
    return unless models[model] && chain[0...-1].all? { %w[limit offset].include?(_1.name.to_s) || models[model]["scopes"].include?(_1.name.to_s) }
    edges=chain.map { CachePaths.lookup(calls,_1) }
    return unless edges.all?
    result=["::Array[#{model}]"]
    AssociationGuard.nodes(fn,Prism::ReturnNode).each do |ret|
      args=ret.arguments&.arguments
      return unless args&.one?
      edge=CachePaths.lookup(calls,args.first)
      return unless relations(edge)
      edges << edge
      result.concat(relations(edge))
    end
    {types:result.uniq,edges:[seed,*edges]}
  end

  def propagate(fn,calls,known,owner)
    tail=fn.body.body.last
    values=[]
    if Prism::IfNode===tail && Prism::ElseNode===tail.subsequent
      [tail.statements,tail.subsequent.statements].each do |arm|
        return unless arm.body.one?
        values << arm.body.first
      end
    elsif Prism::InstanceVariableOrWriteNode===tail && fn.body.body.one?
      values << tail.value
    else
      return
    end
    AssociationGuard.nodes(fn,Prism::ReturnNode).each do |ret|
      args=ret.arguments&.arguments
      return unless args&.one?
      n=args.first
      n=n.body.body.first if Prism::ParenthesesNode===n && n.body.body.one?
      n=n.value if Prism::InstanceVariableWriteNode===n
      values << n
    end
    edges=[]
    deps=[]
    types=values.flat_map do |v|
      edge=CachePaths.lookup(calls,v)
      return unless edge
      edges << edge
      parent=known[v.name]
      if parent && !v.receiver && edge["candidates"]==[owner+"#"+v.name.to_s]
        deps << parent[:key]
        parent[:types]
      else
        relations(edge) || (return)
      end
    end
    return if deps.empty?
    {types:types.uniq,edges:,deps:,memo:Prism::InstanceVariableOrWriteNode===tail ? tail.name : nil}
  end
end

root,prior,methods,index,boot,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
models=JSON.parse(File.read(boot))["models"].to_h { ["::"+_1["name"],_1] }
table=data["methods"].to_h { [_1["key"],_1] }
plans=[]
ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
  next unless rows.any? { _1["site"].last=="to_a" }
  src=File.read("#{root}/#{path}")
  sha=Digest::SHA256.hexdigest(src)
  raise unless rows.all? { _1["site"][1]==sha }
  calls=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
  tree=Prism.parse(src)
  raise unless tree.success?
  tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
    next unless Prism::StatementsNode===cl.body
    owner="::"+cl.constant_path.slice
    defs=cl.body.body.grep(Prism::DefNode).select { !_1.receiver && Prism::StatementsNode===_1.body && table.dig([owner,false,_1.name.to_s],"result")==false }
    known={}
    loop do
      before=known.size
      defs.each do |fn|
        next if known[fn.name]
        p=QueryUnion.list(fn,calls,models) || QueryUnion.propagate(fn,calls,known,owner)
        next unless p
        ids=[sha,owner+"#"+fn.name.to_s]
        ids << "memo:"+p[:memo].to_s if p[:memo]
        next if ids.include?(ENV["REVOKE"])
        known[fn.name]=p.merge(key:[owner,false,fn.name.to_s],ids:)
      end
      break if known.size==before
    end
    plans.concat(known.values)
  end
end
changes=plans.map { [_1[:key],nil,"("+_1[:types].join(" | ")+")"] }
p changes
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
  index:Digest::SHA256.file(index).hexdigest,assumptions:["ordinary stable query chain, relation-preserving mutation and scopes, to_a materialization",
    "normal exits only, no rebindings, same-owner calls, memo empty or from stated branches"]}))
