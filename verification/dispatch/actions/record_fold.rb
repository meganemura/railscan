require_relative "nested_elements"

module RecordFold
  extend self
  def empty(n)
    Prism::HashNode===n && n.elements.empty?
  end

  def local(n,name)
    Prism::LocalVariableReadNode===n && n.name==name
  end

  def fold(fn,index,owner,model)
    return unless model && Prism::StatementsNode===fn.body
    body=fn.body.body.dup
    first=body.first
    returns=AssociationGuard.nodes(fn,Prism::ReturnNode)
    if Prism::IfNode===first
      yes=first.statements&.body
      return unless yes&.size==1
      if body.size==1 && empty(yes.first) && Prism::ElseNode===first.subsequent
        body=first.subsequent.statements.body
      elsif !first.subsequent && returns==[yes.first] && yes.first.arguments&.arguments&.size==1 && empty(yes.first.arguments.arguments.first)
        returns=[]
        body.shift
      else
        return
      end
    end
    return unless returns.empty? && AssociationGuard.nodes(fn,Prism::BlockNode).size==1
    init,iter,last=body
    return unless Prism::LocalVariableWriteNode===init && Prism::CallNode===iter && Prism::BlockNode===iter.block
    params=iter.block.parameters
    return unless Prism::BlockParametersNode===params && params.locals.empty?
    vars=params.parameters
    return unless vars && vars.compact_child_nodes==vars.requireds && vars.requireds.all? { Prism::RequiredParameterNode===_1 }
    row,memo=vars.requireds.map(&:name)
    relation=owner+"::ActiveRecord_Relation"
    if body.size==3 && local(last,init.name) && empty(init.value) && iter.name==:find_each && !iter.arguments && vars.requireds.size==1
      memo=init.name
      query=iter.receiver
      target=relation+"#find_each"
    elsif body.size==2 && local(iter.receiver,init.name) && iter.name==:each_with_object &&
        iter.arguments&.arguments&.size==1 && empty(iter.arguments.arguments.first) && vars.requireds.size==2
      query=init.value
      target="::Enumerable#each_with_object"
    else
      return
    end
    return if row==memo || [row,memo].include?(:_)
    block=iter.block.body
    return unless Prism::StatementsNode===block && block.body.size==1
    write=block.body.first
    return unless AssociationGuard.call(write,:[]=) && local(write.receiver,memo) && write.arguments&.arguments&.size==2
    key,record=write.arguments.arguments
    return unless Prism::HashNode===record && !record.elements.empty?
    fields={}
    record.elements.each do |a|
      return unless Prism::AssocNode===a && Prism::SymbolNode===a.key && a.key.unescaped.match?(/\A[a-z]\w*\z/)
      return if fields.key?(a.key.unescaped)
      fields[a.key.unescaped]=a.value
    end
    edges=[CachePaths.direct(index,iter,target),CachePaths.direct(index,write,"::Hash#[]=")]
    if AssociationGuard.call(query,:select)
      edges << CachePaths.direct(index,query,relation+"#select")
      selected=query.arguments&.arguments
      return unless selected && selected.all? { Prism::SymbolNode===_1 }
      query=query.receiver
    end
    return unless AssociationGuard.call(query,:where) && query.arguments&.arguments&.size==1
    return if query.receiver && !(Prism::ConstantReadNode===query.receiver && "::"+query.receiver.slice==owner)
    args=query.arguments.arguments.first
    return unless Prism::KeywordHashNode===args && args.elements.all? { |a|
      Prism::AssocNode===a && Prism::SymbolNode===a.key &&
        (Prism::NilNode===a.value || (Prism::LocalVariableReadNode===a.value && (!last || a.value.name!=memo)))
    }
    edges << CachePaths.direct(index,query,owner+".where")
    columns=[key,*fields.values].map do |c|
      return unless Prism::CallNode===c && !c.arguments && !c.block && local(c.receiver,row)
      name=c.name.to_s
      return if selected && !selected.map(&:unescaped).include?(name)
      edges << CachePaths.direct(index,c,owner+"#"+name)
      attrs=model.fetch("attributes").select { _1["name"]==name }
      return unless attrs.size==1 && attrs.first["reads"].match?(/\A::[A-Z]\w*\z/) && [true,false].include?(attrs.first["null"])
      attrs.first
    end
    return unless edges.all?
    kt,*values=columns.map { _1["reads"]+(_1["null"] ? "?" : "") }
    pairs=fields.keys.zip(values).map { |name,type| "#{name}: #{type}" }.join(", ")
    {from:"::Hash[untyped, untyped]",to:"::Hash[#{kt}, { #{pairs} }]",columns:,edges:,
      ids:edges.flat_map { _1["candidates"] }.uniq+columns.map { owner+".column."+_1["name"] },
      requires:["stable dispatch and default Hash semantics, no binding escape",
        "standard synchronous relation yields persisted rows with schema reads and no callback mutation",
        "normal exit returns fresh empty hash or same accumulator after zero or more indexed writes"]}
  end
end

NestedElements.project(*ARGV,&RecordFold.method(:fold)) if __FILE__==$PROGRAM_NAME
