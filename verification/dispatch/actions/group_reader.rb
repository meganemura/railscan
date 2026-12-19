require_relative "cache_store_paths"

module GroupReader
  extend self
  def producer(node,index,types)
    return unless Prism::CallNode===node && !node.safe_navigation?
    row=CachePaths.lookup(index,node)
    return unless row && row["hold"].empty? && row["candidates"].size==1
    type=types[row["candidates"].first]
    [type,row] if type
  end

  def resolve(value,tree,index,types)
    return unless AssociationGuard.call(value,:[]) && value.arguments&.arguments&.size==1
    recv=value.receiver
    return producer(recv,index,types) unless Prism::InstanceVariableReadNode===recv
    stores=[]
    tree.breadth_first_search do |n|
      if n.respond_to?(:name) && n.name==recv.name && !(Prism::InstanceVariableReadNode===n)
        return unless Prism::InstanceVariableWriteNode===n
        unless Prism::HashNode===n.value && n.value.elements.empty?
          stores << producer(n.value,index,types)
        end
      end
      false
    end
    stores.first if stores.size==1
  end

  def joined(fn,name)
    join=CachePaths.tail(fn)
    return unless AssociationGuard.call(join,:join)
    map=join.receiver
    return unless Prism::CallNode===map && !map.safe_navigation? && map.name==:map && Prism::BlockNode===map.block
    return unless Prism::ParenthesesNode===map.receiver && map.receiver.body.body.size==1
    choice=map.receiver.body.body.first
    return unless Prism::OrNode===choice && AssociationGuard.call(choice.left,name.to_sym) && !choice.left.receiver &&
      Prism::ArrayNode===choice.right && choice.right.elements.empty?
    return if AssociationGuard.nodes(fn,Prism::NextNode).any?
    choice.left
  end

  def run(root,ledger,data,previous)
    table=data["methods"].to_h { [_1["key"],_1] }
    types={}
    previous["edits"].each do |(owner,single,name),param,type|
      match=type.match(/\A::Hash\[::Integer\??, (::Array\[::\w+\])\]\z/)
      types[owner+"."+name]=match[1] if single && !param && match
    end
    types.each do |target,type|
      raise target unless ledger["rows"].any? { |r| r["candidates"]==[target] && r["original"].end_with?(", #{type}]") }
    end
    writes=Hash.new { |h,k| h[k]=[] }
    classes={}
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless rows.all? { _1["site"][1]==sha }
      tree=Prism.parse(src)
      raise path unless tree.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
        name="::"+cl.constant_path.slice
        classes[name]=classes.key?(name) ? nil : [cl,index]
      end
      tree.value.breadth_first_search do |n|
        name=if n.respond_to?(:write_name)
          n.write_name
        elsif Prism::CallNode===n && n.attribute_write?
          n.name
        end
        if name
          val=case n
          when Prism::CallNode then n.arguments&.arguments&.last
          when Prism::CallOrWriteNode then n.value
          end
          writes[name.to_s] << {path:,sha:,span:AssociationGuard.span(n),source:val&.slice,proof:resolve(val,tree.value,index,types)}
        end
        false
      end
    end
    plans=[]
    ledger["methods"].select { _1["cause"]=="reader" }.each do |m|
      key=m["key"]
      owner,single,name=key
      cl,index=classes[owner]
      next if single || !cl&.body
      refs=writes[name+"="]
      next unless refs.any? && refs.all? { _1[:proof] }
      next unless cl.body.body.grep(Prism::CallNode).any? { |n| AssociationGuard.call(n,:attr_accessor) && !n.receiver &&
        n.arguments.arguments.any? { Prism::SymbolNode===_1 && _1.unescaped==name } }
      next if cl.breadth_first_search { |n| n.respond_to?(:name) && n.name.to_s=="@"+name && !(Prism::InstanceVariableReadNode===n) }
      matches=ledger["rows"].select { _1["site"].last==name+"=" }
      next unless matches.size==refs.size
      refs.each do |ref|
        edges=matches.select do |r|
          path,sha,a,b=r["site"]
          path==ref[:path] && sha==ref[:sha] && [a["line"],a["column"],b["line"],b["column"]]==ref[:span]
        end
        ref[:dispatch]=edges.first if edges.size==1
      end
      next unless refs.all? { _1[:dispatch] }
      results=refs.map { _1[:proof].first }.uniq
      next unless results.size==1
      ids=["closed:"+owner+"#"+name,"element stability"]+refs.map { _1[:proof].last["candidates"].first }.uniq
      plans << {key:,type:results.first+"?",refs:,ids:}
      cl.body.body.grep(Prism::DefNode).each do |fn|
        child=[owner,false,fn.name.to_s]
        next if fn.receiver || !table[child] || table[child]["result"]
        read=joined(fn,name)
        next unless read && CachePaths.direct(index,read,owner+"#"+name)
        plans << {key:child,type:"::String",ids:ids+["Array#join","Array#map"],parent:key}
      end
    end
    plans
  end
end
if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,prev,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  previous=JSON.parse(File.read(prev))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==previous["boot"]
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=GroupReader.run(root,ledger,data,previous)
  edits=[]
  plans.each do |p|
    next if p[:ids].include?(ENV["REVOKE"])
    edits << [p[:key],p[:param],p[:type]]
  end
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,edits:,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    previous:Digest::SHA256.file(prev).hexdigest,assumes:["prior grouped hash matches signatures, standard Hash lookup may miss",
      "all setter entries covered including unknown receivers, no dynamic, external, inherited writes or alias mutation",
      "stable Array contents and normal map and join contracts, no injected exits"]}))
  p edits
end
