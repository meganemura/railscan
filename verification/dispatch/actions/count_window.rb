require_relative "cache_store_paths"

module CountWindow
  extend self
  def local(n,name)
    Prism::LocalVariableReadNode===n && n.name==name
  end

  def chain(fn,inner,owner,index,count)
    return unless Prism::StatementsNode===fn.body && !fn.receiver
    fn.body.body.each_cons(2) do |zero,loop_call|
      next unless Prism::LocalVariableWriteNode===zero && Prism::IntegerNode===zero.value && zero.value.value==0
      next unless Prism::CallNode===loop_call && loop_call.name==:each && Prism::BlockNode===loop_call.block && Prism::StatementsNode===loop_call.block.body
      body=loop_call.block.body.body
      next unless body.size==4
      lookup,amount,send_row,advance=body
      next unless Prism::LocalVariableWriteNode===lookup && AssociationGuard.call(lookup.value,:[]) &&
        Prism::InstanceVariableReadNode===lookup.value.receiver && lookup.value.arguments.arguments.one? &&
        local(lookup.value.arguments.arguments.first,zero.name)
      next unless Prism::LocalVariableWriteNode===amount && Prism::IfNode===amount.value
      test=amount.value
      next unless Prism::ElseNode===test.subsequent && test.statements.body.one? && test.subsequent.statements.body.one?
      field=test.statements.body.first
      alt=test.subsequent.statements.body.first
      next unless AssociationGuard.call(field,count["count_alias"].to_sym) && local(field.receiver,lookup.name) && !field.arguments && Prism::IntegerNode===alt
      next unless Prism::YieldNode===send_row && send_row.arguments
      ctor=send_row.arguments.arguments.last
      next unless AssociationGuard.call(ctor,:new) && Prism::ConstantReadNode===ctor.receiver && ctor.receiver.name==inner.constant_path.name
      args=ctor.arguments.arguments
      next unless args.size==3 && Prism::SelfNode===args.first && local(args[1],zero.name) && local(args[2],amount.name)
      next unless Prism::LocalVariableOperatorWriteNode===advance && advance.name==zero.name && advance.binary_operator==:+ && local(advance.value,amount.name)
      entry=CachePaths.direct(index,ctor,owner+".new")
      read=CachePaths.lookup(index,field)
      next unless entry && read
      return {entry:,read:,query:count["key"],field:count["count_alias"],slot:lookup.value.receiver.name,
        spans:[zero,lookup,amount,send_row,advance].map { AssociationGuard.span(_1) },source:fn.name}
    end
    nil
  end

  def readers(inner,param)
    members=inner.body.body
    defs=members.grep(Prism::DefNode).select { _1.name==:initialize && !_1.receiver }
    return unless defs.one? && Prism::StatementsNode===defs.first.body
    init=defs.first
    writes=init.body.body
    return unless writes.size==3 && writes.all? { Prism::InstanceVariableWriteNode===_1 }
    assignment=writes.last
    return unless local(assignment.value,param)
    ivar=assignment.name
    return unless AssociationGuard.nodes(inner,Prism::InstanceVariableWriteNode).count { _1.name==ivar }==1
    reader=ivar.to_s.delete_prefix("@")
    members.each_cons(2) do |r,a|
      next unless AssociationGuard.call(r,:attr_reader) && !r.receiver && AssociationGuard.call(a,:alias_method) && !a.receiver
      pair=a.arguments.arguments
      next unless pair.size==2 && pair.all? { Prism::SymbolNode===_1 } && pair.last.unescaped==reader
      next unless r.arguments.arguments.any? { Prism::SymbolNode===_1 && _1.unescaped==reader }
      names=[reader,pair.first.unescaped]
      next if members.grep(Prism::DefNode).any? { !_1.receiver && names.include?(_1.name.to_s) }
      return names
    end
    nil
  end
end

root,prior,methods,index,proof,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
query=JSON.parse(File.read(proof))
raise unless data["boot"]==ledger["boot"] && data["boot"]==query["boot"]
table=data["methods"].to_h { [_1["key"],_1] }
counts=query["plans"].select { |p| p["count_alias"] && query["changes"].include?([p["key"],nil,p["to"]]) }
plans=[]
ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
  next unless counts.any? { |p| rows.any? { _1["site"].last==p["count_alias"] } }
  src=File.read("#{root}/#{path}")
  sha=Digest::SHA256.hexdigest(src)
  raise unless rows.all? { _1["site"][1]==sha }
  calls=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
  tree=Prism.parse(src)
  raise unless tree.success?
  tree.value.statements.body.grep(Prism::ClassNode).each do |outer|
    next unless Prism::StatementsNode===outer.body
    outer.body.body.grep(Prism::ClassNode).each do |inner|
      owner="::"+outer.constant_path.slice+"::"+inner.constant_path.slice
      key=[owner,false,"initialize"]
      next unless table[key]
      init=inner.body.body.grep(Prism::DefNode).find { _1.name==:initialize }
      next unless init&.parameters&.requireds&.size==3
      params=init.parameters.requireds.map(&:name)
      names=CountWindow.readers(inner,params.last)
      next unless names
      counts.each do |p|
        outer.body.body.grep(Prism::DefNode).each do |fn|
          route=CountWindow.chain(fn,inner,owner,calls,p)
          next unless route
          ids=["closed:"+owner,sha,"query:"+p["key"].join("/"),"count.integer",*p["ids"]]
          params.zip(["::"+outer.constant_path.slice,"::Integer","::Integer"]).each do |param,type|
            plans << {change:[key,param.to_s,type],route:,ids:param==params.first ? ids.take(2) : ids}
          end
          names.each_with_index do |name,i|
            plans << {change:[[owner,false,name],nil,"::Integer"],route:,ids:ids+["ivar:"+owner]+(i==1 ? ["alias:"+owner] : [])}
          end
        end
      end
    end
  end
end
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
p changes
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
  inputs:[index,proof].map { Digest::SHA256.file(_1).hexdigest },assumptions:["only matching constructor path, no allocate or direct reinitialization",
    "count read on projected rows only, no replacement, integer decoding, standard sequential each and integer addition",
    "stable public reader and alias with no subsequent ivar mutation or reload"]}))
