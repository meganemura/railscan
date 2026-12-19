require_relative "transaction_exit"

module CallbackCollection
  extend self
  def collection(n,index)
    case n
    when Prism::StatementsNode
      return collection(n.body.first,index) if n.body.size==1
    when Prism::IfNode
      return unless Prism::ElseNode===n.subsequent
      a=collection(n.statements,index)
      b=collection(n.subsequent.statements,index)
      return a+b if a && b
    when Prism::ArrayNode
      return [] if n.elements.empty?
      return constructor(n.elements.first,index) if n.elements.size==1
    when Prism::CallNode
      return if n.safe_navigation? || n.block
      if n.name==:+ && n.arguments&.arguments&.size==1
        a=collection(n.receiver,index)
        b=collection(n.arguments.arguments.first,index)
        return a+b if a && b && TransactionExit.lookup(index,n)&.fetch("candidates")==["::Array#+"]
      end
      return unless n.name==:compact && !n.arguments
      m=n.receiver
      return unless Prism::CallNode===m && m.name==:map && !m.arguments && !m.safe_navigation? && Prism::BlockNode===m.block
      scan=m.receiver
      return unless AssociationGuard.call(scan,:scan) && scan.arguments&.arguments&.size==1 &&
        Prism::RegularExpressionNode===scan.arguments.arguments.first
      body=m.block.body
      return constructor(body.body.first,index) if Prism::StatementsNode===body && body.body.size==1
    end
    nil
  end

  def constructor(n,index)
    return unless AssociationGuard.call(n,:new) && Prism::ConstantReadNode===n.receiver
    edge=TransactionExit.lookup(index,n)
    return [edge] if edge && edge["candidates"]==["::"+n.receiver.slice+".new"]
  end

  def run(root,ledger,table)
    defs={}
    calls=Hash.new { |h,k| h[k]=[] }
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless rows.all? { _1["site"][1]==sha }
      parsed=Prism.parse(src)
      raise path unless parsed.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      AssociationGuard.nodes(parsed.value,Prism::CallNode).each { calls[_1.name] << _1 }
      parsed.value.statements.body.grep(Prism::ClassNode).each do |cl|
        next unless cl.body && Prism::ConstantReadNode===cl.constant_path
        owner="::"+cl.constant_path.slice
        cl.body.body.grep(Prism::DefNode).each do |fn|
          next if fn.receiver && !(Prism::SelfNode===fn.receiver)
          key=[owner,!!fn.receiver,fn.name.to_s]
          defs[key]=defs.key?(key) ? nil : [fn,index,cl]
        end
      end
    end
    plans=[]
    defs.each do |target,info|
      next unless info && target[1] && table[target] && !table[target]["result"]
      fn,index=info
      tx,each,guard=TransactionExit.shape(fn,allow_symbol:true)
      next unless tx && !guard && each.name==:each && !each.arguments && Prism::BlockArgumentNode===each.block &&
        Prism::SymbolNode===each.block.expression
      transaction=TransactionExit.lookup(index,tx)
      next unless transaction && TransactionExit::TARGETS.include?(transaction["candidates"].first)
      read=each.receiver
      next unless Prism::CallNode===read && !read.block && !read.arguments && !read.safe_navigation? &&
        Prism::LocalVariableReadNode===read.receiver
      p=read.receiver.name
      next unless fn.parameters&.requireds&.first&.name==p && fn.parameters.compact_child_nodes.size==1
      next if fn.breadth_first_search { |n| n.respond_to?(:name) && n.name==p && !(Prism::RequiredParameterNode===n || Prism::LocalVariableReadNode===n) }
      next unless calls[fn.name].size==1
      site=calls[fn.name].first
      next unless site.arguments&.arguments&.size==1 && Prism::SelfNode===site.arguments.arguments.first && !site.block
      defs.each do |key,entry|
        next unless entry && !key[1] && table[key] && !table[key]["result"]
        caller,ci,cl=entry
        next unless Prism::StatementsNode===caller.body && caller.body.body.size==1
        expr=caller.body.body.first
        expr=expr.statements.body.last if Prism::IfNode===expr && !expr.subsequent && expr.statements&.body&.size==1
        next unless expr.equal?(site) && !AssociationGuard.nodes(caller,Prism::ReturnNode).any?
        edge=TransactionExit.lookup(ci,site)
        next unless edge && edge["candidates"]==[target.first+"."+target.last]
        callbacks=cl.body.body.grep(Prism::CallNode).select { |c| !c.receiver && %i[after_commit after_save].include?(c.name) &&
          c.arguments&.arguments&.any? { Prism::SymbolNode===_1 && _1.unescaped==key.last } }
        next unless callbacks.size==1
        producer=[key.first,false,read.name.to_s]
        next unless defs[producer] && table[producer]
        source,si=defs.fetch(producer)
        next if source.breadth_first_search { |n| [Prism::ReturnNode,Prism::NextNode,Prism::BreakNode].include?(n.class) }
        evidence=collection(source.body,si)
        next unless evidence && !evidence.empty? && evidence.all? { _1["candidates"]==[target.first+".new"] }
        type="::Array[#{target.first}]"
        ids=["entry:"+edge["candidates"].first,transaction["candidates"].first,"producer:"+producer.join("/"),
          "symbol:"+each.block.expression.unescaped,"Array#each","String#scan","Array#map","Array#compact",target.first+".new"]
        ids << "Array#+" if source.breadth_first_search { |n| Prism::CallNode===n && n.name==:+ }
        ids << "callback:"+key.join("/")
        producer_ids=ids.reject { |id| [ids.first,ids[1],ids[3],"Array#each",ids.last].include?(id) }
        edits=[]
        edits << [producer,nil,type] unless table[producer]["result"]
        if ENV["CLOSED_CALLBACK"]=="1" && !ids.include?(ENV["REVOKE"])
          edits.concat([[target,p.to_s,key.first],[target,nil,type+"?"],[key,nil,type+"?"]])
        end
        edits.clear if producer_ids.include?(ENV["REVOKE"])
        plans << {producer_ids:,symbol_dispatch:{name:each.block.expression.unescaped,receiver:target.first,
          complete:false,hold:"lookup on constructed instance not independently checked"},
          producer:,target:,key:,ids:,edge:,transaction:,evidence:,callback:callbacks.first.slice,edits:}
      end
    end
    plans
  end
end
if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"]
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=CallbackCollection.run(root,ledger,table)
  edits=plans.flat_map { _1[:edits] }
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["same indexed source, class definitions, lexical constants, lookup and receiver hierarchy including subclasses",
      "transaction returns yielded value or nil on swallowed rollback; other raised exceptions do not return",
      "closed public callback inputs, stable self, no alias or argument mutation, String scan and standard Array map compact + each with Symbol to_proc, model new returns instance"]}))
  p edits
end
