require_relative "cache_store_paths"

class CallbackArguments
  def initialize(root,ledger,facts)
    @root=root
    @rows=ledger["rows"].group_by { _1["site"].first }
    @files=facts.dig("inputs","files")
    @controllers=facts["controllers"]
    @cache={}
  end

  def file(path)
    @cache[path] ||= begin
      src=File.read("#{@root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      rows=@rows.fetch(path)
      raise unless @files[path]==sha && rows.all? { _1["site"][1]==sha }
      tree=Prism.parse(src)
      raise unless tree.success?
      [tree.value,rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }]
    end
  end

  def origin(controller,callback,slot)
    return if callback["conditional"] || callback["only"] || !callback["except"].empty?
    loc=controller["defined"][callback["method"]]
    return unless loc && @rows[loc["path"]]
    tree,calls=file(loc["path"])
    defs=AssociationGuard.nodes(tree,Prism::DefNode).select { _1.name.to_s==callback["method"] && _1.location.start_line==loc["line"] }
    return unless defs.one?
    fn=defs.first
    writes=AssociationGuard.nodes(fn,Prism::InstanceVariableWriteNode).select { _1.name==slot }
    return unless writes.one? && Prism::LocalVariableReadNode===writes.first.value
    seeds=AssociationGuard.nodes(fn,Prism::LocalVariableWriteNode).select { _1.name==writes.first.value.name }
    return unless seeds.one? && seeds.first.location.end_offset<writes.first.location.start_offset
    c=seeds.first.value
    return unless AssociationGuard.call(c,:find_by) && Prism::ConstantReadNode===c.receiver
    owner="::"+c.receiver.slice
    edge=CachePaths.direct(calls,c,owner+".find_by")
    return unless edge && edge["original"]=="(#{owner} | nil)"
    {type:owner+"?",callback:,loc:,edge:,slot:,write:AssociationGuard.span(writes.first)}
  end

  def trace(edge,pos)
    path=edge["site"].first
    tree,calls=file(path)
    c=AssociationGuard.nodes(tree,Prism::CallNode).find { CachePaths.lookup(calls,_1)==edge }
    return unless c && c.arguments && c.arguments.arguments.none? { Prism::SplatNode===_1 }
    arg=c.arguments.arguments[pos]
    return {entry:edge,type:"nil"} if Prism::NilNode===arg
    return unless Prism::InstanceVariableReadNode===arg
    return if AssociationGuard.nodes(tree,Prism::InstanceVariableWriteNode).any? { _1.name==arg.name }
    fn=AssociationGuard.nodes(tree,Prism::DefNode).find { _1.location.start_offset<c.location.start_offset && _1.location.end_offset>c.location.end_offset }
    return unless fn
    controllers=@controllers.select { _1["defined"][fn.name.to_s]=={"path"=>path,"line"=>fn.location.start_line} }
    return if controllers.empty?
    routes=controllers.map do |ctl|
      options=ctl["callbacks"].filter_map { origin(ctl,_1,arg.name) }
      return unless options.one?
      options.first.merge(controller:ctl["name"])
    end
    return unless routes.map { _1[:type] }.uniq.one?
    {entry:edge,type:routes.first[:type],routes:}
  end

  def plans(table)
    @rows.values.flatten.select { _1["site"].last=="new" && _1["candidates"].one? }.group_by { _1["candidates"].first }.flat_map do |target,entries|
      owner=target.delete_suffix(".new")
      key=[owner,false,"initialize"]
      next [] unless table[key] && entries.all? { _1["site"].first.start_with?("app/controllers/") && _1["hold"].empty? }
      classes=@rows.keys.grep(%r{^app/models/}).flat_map do |path|
        file(path).first.statements.body.grep(Prism::ClassNode).filter_map { |cl| [cl,path] if "::"+cl.constant_path.slice==owner }
      end
      next [] unless classes.one?
      cl,path=classes.first
      init=cl.body.body.grep(Prism::DefNode).find { !_1.receiver && _1.name==:initialize }
      next [] unless init && init.parameters && Prism::StatementsNode===init.body
      init.parameters.requireds.each_with_index.flat_map do |param,i|
        next [] unless table[key]["params"][param.name.to_s]==false
        paths=entries.map { trace(_1,i) }
        next [] unless paths.all?
        types=paths.map { _1[:type] }.uniq-["nil"]
        next [] unless types.one?
        ids=["closed:"+owner,@files[path],*paths.flat_map { |p| [p[:entry]["site"][1],*Array(p[:routes]).map { _1[:controller]+"#"+_1[:callback]["method"] }] }].uniq
        result=[{change:[key,param.name.to_s,types.first],paths:,ids:}]
        init.body.body.grep(Prism::InstanceVariableWriteNode).each do |w|
          next unless Prism::LocalVariableReadNode===w.value && w.value.name==param.name
          next unless AssociationGuard.nodes(cl,Prism::InstanceVariableWriteNode).count { _1.name==w.name }==1
          name=w.name.to_s.delete_prefix("@")
          dest=[owner,false,name]
          next unless table.dig(dest,"result")==false && cl.body.body.any? { |n| AssociationGuard.call(n,:attr_reader) && !n.receiver &&
            n.arguments&.arguments&.any? { Prism::SymbolNode===_1 && _1.unescaped==name } }
          result << {change:[dest,nil,types.first],dep:key,ids:ids+["reader:"+owner+"#"+name]}
        end
        result
      end
    end
  end
end

root,prior,methods,index,boot,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
table=data["methods"].to_h { [_1["key"],_1] }
plans=CallbackArguments.new(root,ledger,JSON.parse(File.read(boot))).plans(table)
changes=plans.reject { _1[:ids].include?(ENV["REVOKE"]) }.map { _1[:change] }
p changes
FileUtils.cp_r(prior,out)
SlotPatch.apply(prior,out,data,table,changes)
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({plans:,changes:,verified:false,rename:false,boot:data["boot"],
  index:Digest::SHA256.file(index).hexdigest,assumptions:["listed constructors only, fresh controller, slot nil until traced callback",
    "stable callback and controller dispatch, no other writes or reader overrides, ordinary find_by and initialization"]}))
