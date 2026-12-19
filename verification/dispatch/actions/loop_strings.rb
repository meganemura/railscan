require_relative "cache_store_paths"
module LoopStrings
  extend self

  def seed(fn)
    return unless Prism::StatementsNode===fn.body && fn.body.body.size==3 && AssociationGuard.nodes(fn,Prism::ReturnNode).empty?
    init,loop_node,out=fn.body.body
    return unless Prism::LocalVariableWriteNode===init && Prism::StringNode===init.value &&
      Prism::WhileNode===loop_node && Prism::LocalVariableReadNode===out && out.name==init.name
    stores=[]
    loop_node.breadth_first_search do |n|
      if n.respond_to?(:name) && n.name==init.name && !(Prism::LocalVariableReadNode===n)
        return unless Prism::LocalVariableOperatorWriteNode===n && n.binary_operator==:+
        stores << AssociationGuard.span(n)
      end
      false
    end
    stores unless stores.empty?
  end

  def walk(body,owner,index,table,defs,macros)
    body.body.each do |n|
      if Prism::ClassNode===n && n.body && Prism::ConstantReadNode===n.constant_path
        walk(n.body,owner+"::"+n.constant_path.slice,index,table,defs,macros)
      elsif Prism::DefNode===n && (!n.receiver || Prism::SelfNode===n.receiver)
        k=[owner,!!n.receiver,n.name.to_s]
        next unless table[k]
        defs[k]=defs.key?(k) ? nil : [n,index]
      elsif AssociationGuard.call(n,:attr_accessor) && !n.receiver
        n.arguments&.arguments&.grep(Prism::SymbolNode)&.each { |a| macros[[owner,false,a.unescaped]]=n }
      end
    end
  end

  def derive(root,data,ledger)
    table=data["methods"].to_h { [_1["key"],_1] }
    defs={}
    macros={}
    calls=Hash.new { |h,k| h[k]=[] }
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless rows.all? { _1["site"][1]==sha }
      tree=Prism.parse(src)
      raise path unless tree.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      walk(tree.value.statements,"",index,table,defs,macros)
      AssociationGuard.nodes(tree.value,Prism::CallNode).each { calls[_1.name.to_s] << [path,_1,index] }
    end
    defs.compact!
    plans={}
    args=[]
    defs.each do |k,(fn,_)|
      next if k.last=="initialize" || table[k]["result"]
      stores=seed(fn)
      next unless stores
      plans[k]={key:k,type:"::String",stores:,ids:["String#+",k.join("/")]}
      param=fn.parameters&.requireds&.first&.name
      next unless k[1] && param && table[k]["params"][param.to_s]==false
      refs=calls[k.last]
      edges=refs.map { |_,c,i| CachePaths.direct(i,c,k.first+"."+k.last) if Prism::IntegerNode===c.arguments&.arguments&.first }
      next if edges.empty? || edges.include?(nil)
      specs=[]
      Dir.glob("spec/**/*.rb",base:root).each do |path|
        src=File.read("#{root}/#{path}")
        next unless src.include?(k.last)
        tree=Prism.parse(src)
        raise path unless tree.success?
        AssociationGuard.nodes(tree.value,Prism::CallNode).select { _1.name.to_s==k.last }.each do |c|
          specs << ([path,Digest::SHA256.hexdigest(src),AssociationGuard.span(c)] if c.receiver&.slice==k.first.delete_prefix("::") && Prism::IntegerNode===c.arguments&.arguments&.first)
        end
      end
      args << {key:k,param:param.to_s,type:"::Integer",edges:,specs:,ids:["closed-input",k.join("/")]} unless specs.include?(nil)
    end
    loop do
      before=plans.size
      known=plans.values.select { _1[:type]=="::String" }.to_h do |p|
        owner,single,name=p[:key]
        [owner+(single ? "." : "#")+name,p]
      end
      defs.each do |k,(fn,index)|
        next if k.last=="initialize" || table[k]["result"] || plans.key?(k)
        t=CachePaths.tail(fn)
        optional=Prism::IfNode===t && !t.subsequent
        t=t.statements&.body&.last if optional
        next unless Prism::CallNode===t && !t.block && !t.safe_navigation?
        ids=[]
        if t.attribute_write?
          next unless Prism::SelfNode===t.receiver && t.arguments&.arguments&.size==1
          t=t.arguments.arguments.first
          ids << "assignment-rhs"
        end
        if AssociationGuard.call(t,:downcase) && !t.arguments
          t=t.receiver
          ids << "String#downcase"
        end
        edge=CachePaths.lookup(index,t)
        next unless edge && edge["hold"].empty? && edge["candidates"].size==1 && (p=known[edge["candidates"].first])
        plans[k]={key:k,type:optional ? "::String?" : "::String",edge:,parent:p[:key],ids:p[:ids]+ids+[k.join("/")]}
      end
      macros.each do |k,macro|
        next unless table[k] && !table[k]["result"] && !plans.key?(k) && !defs[k]
        init,i=defs[[k.first,false,"initialize"]]
        next unless init && Prism::StatementsNode===init.body && AssociationGuard.nodes(init,Prism::ReturnNode).empty?
        stores=init.body.body.select { |c| AssociationGuard.call(c,(k.last+"=").to_sym) && Prism::SelfNode===c.receiver }
        next unless stores.size==1 && stores.first.arguments&.arguments&.size==1
        rhs=stores.first.arguments.arguments.first
        edge=CachePaths.lookup(i,rhs)
        next unless edge && edge["hold"].empty? && edge["candidates"].size==1 && (p=known[edge["candidates"].first])
        writes=ledger["rows"].select { _1["site"].last==k.last+"=" }
        next unless writes.size==1 && writes.first["candidates"]==[k.first+"#"+k.last+"="]
        plans[k]={key:k,type:"::String",parent:p[:key],edge:,writes:,macro:AssociationGuard.span(macro),
          ids:p[:ids]+["closed-reader",k.join("/")]}
      end
      break if plans.size==before
    end
    plans.values+args
  end
end
if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=LoopStrings.derive(root,data,ledger)
  edits=[]
  plans.each do |p|
    next if p[:ids].any? { _1.start_with?("closed-") } && ENV["CLOSED_LOOP"]!="1"
    next if p[:ids].include?(ENV["REVOKE"])
    edits << [p[:key],p[:param],p[:type]]
  end
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,edits:,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["finite normal exits, String#+ and downcase, stable dispatch including loop local and constructor",
      "CLOSED_LOOP: all entries indexed plus specs, no external sends, allocation bypass, reflective changes, early escape or hidden writes"]}))
end
