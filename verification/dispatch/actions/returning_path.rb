require_relative "cache_store_paths"

module ReturningPath
  extend self
  def seed(c,index,model,owner)
    return unless model && AssociationGuard.call(c,:[]) && c.arguments&.arguments&.size==1
    key=c.arguments.arguments.first
    first=c.receiver
    return unless Prism::StringNode===key && AssociationGuard.call(first,:first) && !first.arguments
    up=first.receiver
    return unless AssociationGuard.call(up,:upsert) && Prism::ConstantReadNode===up.receiver && "::"+up.receiver.slice==owner
    args=up.arguments&.arguments
    return unless args&.size==2 && Prism::HashNode===args.first && Prism::KeywordHashNode===args.last
    options=args.last.elements
    return unless options.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key }
    names=options.map { _1.key.unescaped }
    return unless names.uniq==names && names.include?("returning")
    col=options.fetch(names.index("returning")).value
    return unless Prism::SymbolNode===col && key.unescaped==col.unescaped
    attrs=model["attributes"].select { _1["name"]==key.unescaped }
    return unless attrs.one? && attrs.first["reads"]=="::Integer"
    edge=CachePaths.direct(index,up,"::ActiveRecord::Querying#upsert")
    follow=[first,c].map { CachePaths.lookup(index,_1) }
    return unless edge && follow.all? { _1 && _1["candidates"].empty? && _1["original"]=="untyped" }
    {to:"::Integer?",column:attrs.first,edges:[edge,*follow],
      conditional:["ActiveRecord::Result#first via Enumerable","Hash#[]"],
      ids:[owner+".column."+key.unescaped,"returning.integer","result.first","hash.lookup"]}
  end
end

root,prior,methods,index,boot,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
models=JSON.parse(File.read(boot))["models"].group_by { "::"+_1["name"] }
table=data.fetch("methods").to_h { [_1["key"],_1] }
plans={}
pending={}
ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
  src=File.read("#{root}/#{path}")
  sha=Digest::SHA256.hexdigest(src)
  raise path unless rows.all? { _1["site"][1]==sha }
  tree=Prism.parse(src)
  raise path unless tree.success?
  calls=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
  tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
    next unless Prism::StatementsNode===cl.body && Prism::ConstantReadNode===cl.constant_path
    owner="::"+cl.constant_path.slice
    cl.body.body.grep(Prism::DefNode).each do |fn|
      next if fn.receiver && !(Prism::SelfNode===fn.receiver)
      key=[owner,!!fn.receiver,fn.name.to_s]
      next unless table[key] && !table[key]["result"]
      c=CachePaths.tail(fn)
      next unless Prism::CallNode===c && !c.block && !c.safe_navigation? && !c.attribute_write?
      if fn.receiver && models[owner]&.one? && (p=ReturningPath.seed(c,calls,models[owner].first,owner))
        raise if plans.key?(key)
        plans[key]=p.merge(key:)
      elsif Prism::ConstantReadNode===c.receiver || (!c.receiver && fn.receiver)
        target=c.receiver ? "::"+c.receiver.slice : owner
        edge=CachePaths.direct(calls,c,target+"."+c.name.to_s)
        pending[key]=[[target,true,c.name.to_s],edge] if edge
      end
    end
  end
end
loop do
  old=plans.size
  pending.each do |key,(dep,edge)|
    next if plans[key] || !plans[dep]
    plans[key]={key:,dep:,edges:[edge],to:plans[dep][:to],ids:plans[dep][:ids]+edge["candidates"]}
  end
  break if old==plans.size
end
plans=plans.values.reject { _1[:ids].include?(ENV["REVOKE"]) }
p plans.map { _1[:key] }
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,plans.map { [_1[:key],nil,_1[:to]] })
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,verified:false,rename:false,boot:data["boot"],
  inputs:[methods,index].map { Digest::SHA256.file(_1).hexdigest },
  assumptions:["unique stable definitions, no override, nonlocal exit or reload",
    "adapter supports returning and decodes stored integers as Integer or nil",
    "ordinary Result rows and Hash access; empty result raises on nil[], missing column returns nil"]}))
