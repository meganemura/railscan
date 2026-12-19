require_relative "cache_store_paths"

module FiniteDuration
  extend self
  def fields(hash)
    return unless Prism::HashNode===hash && hash.elements.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key }
    result=hash.elements.to_h { [_1.key.unescaped,_1.value] }
    result if result.size==hash.elements.size
  end

  def analyze(mod,fn)
    return unless Prism::StatementsNode===fn.body && fn.body.body.one?
    branch=fn.body.body.first
    return unless Prism::IfNode===branch && Prism::ElseNode===branch.subsequent && branch.subsequent.statements.body.one?
    fallback=branch.subsequent.statements.body.first
    return unless Prism::ConstantReadNode===fallback && branch.statements.body.size==6
    num,pos,guard,label,split,record=branch.statements.body
    return unless Prism::LocalVariableWriteNode===num && AssociationGuard.call(num.value,:to_i) &&
      Prism::LocalVariableWriteNode===label && AssociationGuard.call(label.value,:[]) &&
      Prism::MultiWriteNode===split && split.lefts.size==2 && Prism::IfNode===split.value
    return unless [pos,guard].all? { Prism::UnlessNode===_1 && _1.statements.slice=="return #{fallback.name}" }
    lookup=label.value
    return unless Prism::ConstantReadNode===lookup.receiver && guard.predicate.slice=="#{lookup.receiver.name}.include? #{lookup.arguments.slice}"
    constants=mod.body.body.grep(Prism::ConstantWriteNode).to_h { [_1.name,_1.value] }
    map=constants[lookup.receiver.name]
    return unless AssociationGuard.call(map,:freeze) && Prism::HashNode===map.receiver &&
      map.receiver.elements.all? { Prism::AssocNode===_1 && Prism::StringNode===_1.key && Prism::StringNode===_1.value }
    options=map.receiver.elements.map { _1.value.unescaped }
    test=split.value
    return unless Prism::ElseNode===test.subsequent && AssociationGuard.call(test.predicate,:==) &&
      test.predicate.receiver.slice==label.name.to_s && Prism::StringNode===test.predicate.arguments.arguments.first
    yes,no=[test.statements,test.subsequent.statements].map { _1.body.first }
    return unless [yes,no].all? { Prism::ArrayNode===_1 && _1.elements.size==2 } &&
      no.elements.map(&:slice)==[num.name.to_s,label.name.to_s] && Prism::StringNode===yes.elements.last &&
      AssociationGuard.call(yes.elements.first,:*) && yes.elements.first.receiver.slice==num.name.to_s &&
      Prism::IntegerNode===yes.elements.first.arguments.arguments.first
    names=(options-[test.predicate.arguments.arguments.first.unescaped])+[yes.elements.last.unescaped]
    base=fields(constants[fallback.name])
    active=fields(record)
    return unless base && active && base.keys.sort==active.keys.sort
    types={}
    active.each do |k,v|
      other=base.fetch(k)
      types[k]=case v
      when Prism::InterpolatedStringNode,Prism::StringNode
        "::String" if Prism::StringNode===other
      when Prism::FalseNode,Prism::TrueNode
        "bool" if Prism::FalseNode===other || Prism::TrueNode===other
      when Prism::LocalVariableReadNode
        if v.name==split.lefts.first.name && Prism::IntegerNode===other
          "::Integer"
        elsif v.name==split.lefts.last.name && Prism::StringNode===other
          names << other.unescaped
          "::String"
        end
      when Prism::CallNode
        "::String" if AssociationGuard.call(v,:strip) && AssociationGuard.call(v.receiver,:pluralize) && Prism::StringNode===other
      end
    end
    return if types.values.include?(nil)
    unit=active.key(active.values.find { _1.slice==split.lefts.last.name.to_s })
    number=active.key(active.values.find { _1.slice==split.lefts.first.name.to_s })
    return unless unit && number
    {type:"{ "+types.map { |k,t| "#{k}: #{t}" }.join(", ")+" }",number:,unit:,names:names.uniq,
     constants:[fallback.name,lookup.receiver.name],branch:AssociationGuard.span(branch)}
  end
end

root,prior,methods,index,out=ARGV
raise if File.exist?(out)
data=JSON.parse(File.read(methods))
ledger=JSON.parse(File.read(index))
raise unless data["boot"]==ledger["boot"]
table=data["methods"].to_h { [_1["key"],_1] }
plans=[]
ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
  next unless rows.any? { _1["site"].last=="public_send" }
  src=File.read("#{root}/#{path}")
  sha=Digest::SHA256.hexdigest(src)
  raise unless rows.all? { _1["site"][1]==sha }
  tree=Prism.parse(src)
  raise unless tree.success?
  tree.value.statements.body.grep(Prism::ModuleNode).each do |mod|
    owner="::"+mod.constant_path.slice
    defs=mod.body.body.grep(Prism::DefNode)
    defs.reject(&:receiver).each do |fn|
      facts=FiniteDuration.analyze(mod,fn)
      next unless facts
      key=[owner,false,fn.name.to_s]
      ids=[sha,"constants:"+owner,"String#pluralize","match.to_i"]
      plans << {change:[key,nil,facts[:type]],ids:,facts:} if table.dig(key,"result")==false
      defs.select { Prism::SelfNode===_1.receiver }.each do |consumer|
        arg=consumer.parameters&.requireds&.first&.name
        tail=CachePaths.tail(consumer)
        next unless arg && tail&.slice=="#{arg}[:#{facts[:number]}].public_send(#{arg}[:#{facts[:unit]}].downcase).ago"
        selectors=facts[:names].map(&:downcase)
        next unless (selectors-%w[hour day week month year minute second]).empty?
        dest=[owner,true,consumer.name.to_s]
        entries=ledger["rows"].select { _1["candidates"].include?(owner+"."+consumer.name.to_s) }
        next unless entries.any? && entries.all? { _1["hold"].empty? }
        deps=ids+["closed:"+owner+"."+consumer.name.to_s,*entries.map { _1["site"][1] }]
        plans << {change:[dest,arg.to_s,facts[:type]],ids:deps,entries:}
        plans << {change:[dest,nil,"(::Time | ::ActiveSupport::TimeWithZone)"],ids:deps+["Duration#ago",*selectors],selectors:,
          span:AssociationGuard.span(tail.receiver),entry_condition:"all callers pass producer values with unchanged finite unit strings"}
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
  index:Digest::SHA256.file(index).hexdigest,assumptions:["stable constants and records, match captures and core conversions, no nonlocal exit",
    "consumer inputs all unchanged producer outputs, standard ActiveSupport duration and Time.current"]}))
