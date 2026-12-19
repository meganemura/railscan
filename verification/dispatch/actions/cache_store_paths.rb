require_relative "transaction_exit"

module CachePaths
  extend self
  def lookup(index,c)
    return unless Prism::CallNode===c && !c.safe_navigation?
    l=c.location
    e=c.block ? c.closing_loc || c.arguments&.location || c.message_loc : l
    rows=index[[l.start_line,l.start_column,e.end_line,e.end_column,c.name.to_s]]
    rows.first if rows&.size==1
  end

  def direct(index,c,target)
    row=lookup(index,c)
    row if row && row["hold"].empty? && row["candidates"]==[target]
  end

  def tail(fn)
    return unless Prism::StatementsNode===fn.body
    return if fn.breadth_first_search { |n| Prism::ReturnNode===n || Prism::BreakNode===n }
    fn.body.body.last
  end

  def store(index,c,operation)
    return unless AssociationGuard.call(c,operation) && AssociationGuard.call(c.receiver,:cache)
    cache=direct(index,c.receiver,"::Rails.cache")
    row=lookup(index,c)
    [cache,row] if cache && row
  end

  def analyze(root,ledger,table,facts)
    plans=[]
    calls=Hash.new { |h,k| h[k]=[] }
    defs={}
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless rows.all? { _1["site"][1]==sha }
      tree=Prism.parse(src)
      raise path unless tree.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      AssociationGuard.nodes(tree.value,Prism::CallNode).each { calls[_1.name] << [path,_1,index] }
      tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
        next unless cl.body && Prism::ConstantReadNode===cl.constant_path
        cl.body.body.grep(Prism::DefNode).each do |fn|
          next unless Prism::SelfNode===fn.receiver
          key=["::"+cl.constant_path.slice,true,fn.name.to_s]
          next unless table[key]
          defs[key]=defs.key?(key) ? nil : [fn,index]
        end
      end
    end
    templates=facts["templates"].flat_map do |t|
      tree=Prism.parse("def template\n"+t["code"]+"\nend")
      raise t["path"] unless tree.success?
      AssociationGuard.nodes(tree.value,Prism::CallNode).map { |c| [t["path"],c] }
    end
    defs.compact!
    defs.each do |key,(fn,index)|
      next if table[key]["result"]
      write=tail(fn)
      evidence=store(index,write,:write)
      next unless evidence
      contract=["Rails.cache","Store#write",key.join("/")]
      plans << {key:,type:"bool?",ids:contract,edges:evidence}
      target=key.first+"."+key.last
      defs.each do |child,(wrapper,ci)|
        next if table[child]["result"]
        send=tail(wrapper)
        edge=direct(ci,send,target)
        next unless edge
        plans << {key:child,type:"bool?",ids:contract+[child.join("/")],edges:[edge]}
      end
      args=write.arguments&.arguments
      next unless args && args.size>=2 && Prism::CallNode===args.first && !args.first.receiver
      builder=args.first
      route=key.first+"."+builder.name.to_s
      next unless direct(index,builder,route)
      keydef=defs[[key.first,true,builder.name.to_s]]&.first
      next unless keydef && Prism::InterpolatedStringNode===tail(keydef)
      sym=fn.parameters&.requireds&.first&.name
      next unless sym && builder.arguments&.arguments&.first&.slice==sym.to_s
      refs=calls[fn.name]
      next unless refs.any? && refs.all? { |_,c,i| direct(i,c,target) && Prism::SymbolNode===c.arguments&.arguments&.first }
      writes=refs.map { |_,c,i| [c.arguments.arguments.first.unescaped,direct(i,c,target)] }
      base=["closed:"+target,"symbol inputs",route]
      next if templates.any? { |_,c| c.name==fn.name }
      plans << {key:,param:sym.to_s,type:"::Symbol",ids:base,edges:writes} if table[key]["params"][sym.to_s]==false
      defs.each do |reader,(method,ri)|
        next unless reader.first==key.first && !table[reader]["result"]
        last=tail(method)
        next unless AssociationGuard.call(last,:html_safe) && Prism::ParenthesesNode===last.receiver
        expr=last.receiver.body.body.last
        next unless Prism::OrNode===expr && Prism::StringNode===expr.right
        read=expr.left
        re=store(ri,read,:read)
        next unless re
        k=read.arguments&.arguments&.first
        name=method.parameters&.requireds&.first&.name
        next unless name && direct(ri,k,route) && k.arguments&.arguments&.first&.slice==name.to_s
        inputs=templates.select { |_,c| c.name==method.name }
        next unless inputs.any? && calls[method.name].empty? && inputs.all? { |_,c|
          c.receiver&.slice==key.first.delete_prefix("::") && Prism::SymbolNode===c.arguments&.arguments&.first }
        reads=inputs.map { |path,c| [c.arguments.arguments.first.unescaped,path,AssociationGuard.span(c)] }
        ids=["closed:"+reader.join("/"),"symbol inputs"]
        plans << {key:reader,param:name.to_s,type:"::Symbol",ids:,edges:reads} if table[reader]["params"][name.to_s]==false
        next unless (reads.map(&:first)-writes.map(&:first)).empty?
        value=args[1]
        next unless Prism::LocalVariableReadNode===value
        stores=AssociationGuard.nodes(fn,Prism::LocalVariableWriteNode).select { _1.name==value.name }
        next unless stores.size==1 && fn.body.body[-2].equal?(stores.first)
        origin=lookup(index,stores.first.value)
        next unless origin && origin["candidates"].size==1 && origin["hold"].empty?
        plans << {key:reader,type:"::String",ids:ids+base+["Rails.cache","Store#read","closed key space","String#html_safe","String:"+origin["candidates"].first],
          edges:re+[origin],builder:tail(keydef).slice,writes:,reads:}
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
  plans=CachePaths.analyze(root,ledger,table,JSON.parse(File.read(boot)))
  edits=[]
  plans.each do |p|
    next if p[:ids].include?(ENV["REVOKE"])
    next if p[:ids].include?("symbol inputs") && ENV["CLOSED_KEYS"]!="1"
    next if p[:ids].include?("closed key space") && ENV["STRING_CACHE"]!="1"
    edits << [p[:key],p[:param],p[:type]]
  end
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,edits:,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["stable dispatch including blocks and descendants, no nonlocal bypass; configured stores implement write true/false/nil",
      "CLOSED_KEYS: all key inputs are indexed Ruby and compiled view calls, no splat, reflective, external or alternate entries",
      "STRING_CACHE: writer origin returns String, stable key function and serialization, no old or external values, collisions or hidden mutations"]}))
  p edits
end
