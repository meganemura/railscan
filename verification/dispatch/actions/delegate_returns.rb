require_relative "cache_store_paths"

module DelegateReturns
  extend self
  attr_accessor :models
  def resolve(expr,tree,index,seen=[])
    return {unknown:"cycle"} if seen.include?(expr)
    if Prism::LocalVariableReadNode===expr || Prism::InstanceVariableReadNode===expr
      kind=Prism::LocalVariableReadNode===expr ? Prism::LocalVariableWriteNode : Prism::InstanceVariableWriteNode
      # Require the write to precede the use in an enclosing statement list.
      enclosing=AssociationGuard.nodes(tree,Prism::StatementsNode).select do |list|
        list.location.start_offset<=expr.location.start_offset && list.location.end_offset>=expr.location.end_offset
      end
      writes=enclosing.flat_map { |list| list.body.grep(kind).select { _1.name==expr.name && _1.location.end_offset<=expr.location.start_offset } }
      return {unknown:"no unique dominating assignment",expr:expr.slice} unless writes.one?
      w=writes.first
      child=resolve(w.value,tree,index,seen+[expr])
      return child.merge(writes:[AssociationGuard.span(w),*child[:writes]])
    end
    return {kind:"Array",literal:true} if Prism::ArrayNode===expr
    return {unknown:"non-call value"} unless Prism::CallNode===expr && !expr.safe_navigation?
    e=CachePaths.lookup(index,expr)
    return {unknown:"missing edge",expr:expr.slice} unless e
    type=e["original"]
    if type.match?(/\A::[A-Z]\w*::ActiveRecord_(Relation|Associations_CollectionProxy)\z/)
      return {kind:"Relation",edges:[e],type:}
    end
    return {kind:"Array",edges:[e],type:} if type.start_with?("::Array[")
    if expr.name==:map && Prism::BlockArgumentNode===expr.block && Prism::SymbolNode===expr.block.expression
      return {kind:"Array",edges:[e],condition:"standard Enumerable#map on source"}
    end
    if !expr.block && expr.receiver && (models || %i[where joins includes order limit offset merge load load_async].include?(expr.name))
      builtin=%i[where joins includes order limit offset merge load load_async].include?(expr.name)
      base=resolve(expr.receiver,tree,index,seen+[expr])
      owner=base[:type].to_s.split("::ActiveRecord_").first
      scope=models&.dig(owner,"scopes")&.include?(expr.name.to_s)
      if (builtin || scope) && base[:kind]=="Relation" && !(expr.name==:where && !expr.arguments)
        return base.merge(edges:[e,*base[:edges]],condition:"relation-preserving suffix")
      end
      return base.merge(edges:[e,*base[:edges]]) if builtin && !base[:kind]
    end
    {unknown:"unresolved source",expr:expr.slice,edges:[e]}
  end
end

root,prior,methods,index,inventory,out,boot=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
input=JSON.parse(File.read(inventory))
raise unless data["boot"]==ledger["boot"] && data["boot"]==input["boot"] && input["index"]==Digest::SHA256.file(index).hexdigest
table=data["methods"].to_h { [_1["key"],_1] }
if boot
  raise unless Digest::SHA256.file(boot).hexdigest==data["boot"]
  DelegateReturns.models=JSON.parse(File.read(boot))["models"].to_h { ["::"+_1["name"],_1] }
end
rows=ledger["rows"].group_by { _1["site"].first }
plans=[]
input["delegates"].each do |d|
  next unless d.dig("definition","candidates")==["::Module#delegate"] && d["definition"]["hold"].empty? && d["entries"].any?
  paths=d["entries"].map do |entry|
    path,sha,a,b=entry["edge"]["site"]
    src=File.read("#{root}/#{path}")
    raise path unless sha==Digest::SHA256.hexdigest(src)
    tree=Prism.parse(src)
    raise path unless tree.success?
    calls=rows.fetch(path).group_by { |r| _,_,s,t,name=r["site"]; [s["line"],s["column"],t["line"],t["column"],name] }
    hits=AssociationGuard.nodes(tree.value,Prism::DefNode).filter_map do |fn|
      ctor=AssociationGuard.nodes(fn,Prism::CallNode).find { _1.name==:new && AssociationGuard.span(_1)==[a,b].flat_map { |p| p.values_at("line","column") } }
      next unless ctor && ctor.arguments
      arg=ctor.arguments.arguments.fetch(d["position"])
      raise unless arg.slice==entry["argument"]
      result=DelegateReturns.resolve(arg,fn,calls)
      if boot && result[:unknown] && Prism::InstanceVariableReadNode===arg && !result[:writes]
        owner=tree.value.statements.body.grep(Prism::ClassNode).find { _1.body&.body&.include?(fn) }
        if owner
          target="::"+owner.constant_path.slice+"#"+fn.name.to_s
          incoming=ledger["rows"].select { _1["candidates"].include?(target) }
          if incoming.one? && incoming.first["site"].first==path
            call=AssociationGuard.nodes(owner,Prism::CallNode).find { CachePaths.direct(calls,_1,target)==incoming.first }
            if call && !call.receiver
              parent=AssociationGuard.nodes(owner,Prism::DefNode).find { _1.location.start_offset<call.location.start_offset && _1.location.end_offset>call.location.end_offset }
              if parent
                defs=AssociationGuard.nodes(parent,Prism::StatementsNode).flat_map do |list|
                  list.body.each_cons(2).filter_map { |w,c| w if c==call && Prism::InstanceVariableWriteNode===w && w.name==arg.name }
                end
                result=DelegateReturns.resolve(defs.first.value,parent,calls).merge(incoming:incoming.first) if defs.one?
              end
            end
          end
        end
      end
      result.merge(action:fn.name)
    end
    raise unless hits.one?
    hits.first.merge(site:entry["edge"]["site"],id:"#{path}@#{a["line"]}")
  end
  p paths.map { [_1[:id],_1[:kind] || _1[:unknown]] }
  next unless paths.any? { _1[:kind] }
  ids=["closed_constructor",d["sha"],"stable:"+d["slot"],"Module#delegate",*paths.map { _1[:id] }]
  d["names"].each do |name|
    key=[d["owner"],false,name]
    next unless table.dig(key,"result")==false
    type={"length"=>"::Integer","size"=>"::Integer","empty?"=>"bool","any?"=>"bool"}[name]
    next unless type
    required=ids+["Array#"+name,"Relation#"+name]
    required << "no_grouped_count" if name=="size"
    plans << {key:,type:,ids:required,paths:,definition:d["definition"],obligations:paths.filter_map { _1[:id] unless _1[:kind] }}
  end
end
changes=plans.reject { |p| p[:ids].include?(ENV["REVOKE"]) || (ENV["STRICT_INPUT"] && p[:obligations].any?) }.map { [_1[:key],nil,_1[:type]] }
p changes
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
  inputs:[index,inventory].map { Digest::SHA256.file(_1).hexdigest },
  assumptions:["only listed constructors, no intervening writes, argument or slot rebinding, no overriding delegate",
    "unresolved input sites must independently satisfy Array or Relation contract, no custom collection semantics",
    "normal return, block break excluded; size additionally requires loaded or non-grouped count"]}))
