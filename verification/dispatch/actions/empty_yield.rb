require_relative "cache_store_paths"

module EmptyYield
  extend self
  def branch(n)
    return unless Prism::IfNode===n
    p=n.predicate
    return unless AssociationGuard.call(p,:==) && p.arguments.arguments.one? && Prism::SymbolNode===p.arguments.arguments.first
    lhs=p.receiver
    return unless Prism::CallNode===lhs && !lhs.arguments && !lhs.block && !lhs.safe_navigation?
    [lhs.name,p.arguments.arguments.first.unescaped,lhs.receiver&.slice]
  end

  def none(n)
    n=n.body.body.first if Prism::ParenthesesNode===n && n.body.body.one?
    n=n.value if Prism::InstanceVariableWriteNode===n
    AssociationGuard.call(n,:none) && !n.arguments
  end

  def analyze(defs,producer,selector,memo)
    dispatch=defs.fetch(selector["key"].last)
    read=defs.fetch(memo["key"].last)
    list=defs.fetch(producer["key"].last)
    test=dispatch.body.body.last
    guard=branch(test)
    return unless guard && !guard.last && test.statements.body.one?
    invoke=test.statements.body.first
    return unless AssociationGuard.call(invoke,list.name) && !invoke.receiver
    return unless read.body.body.one? && Prism::InstanceVariableOrWriteNode===read.body.body.first
    cache=read.body.body.first
    return unless AssociationGuard.call(cache.value,dispatch.name) && !cache.value.receiver
    return unless AssociationGuard.nodes(dispatch,Prism::ReturnNode).all? { _1.arguments&.arguments&.one? && none(_1.arguments.arguments.first) }
    returns=AssociationGuard.nodes(list,Prism::ReturnNode)
    exits=returns.map do |ret|
      args=ret.arguments&.arguments
      return unless args&.one? && Prism::CallNode===args.first && !args.first.receiver
      helper=defs[args.first.name.to_s]
      return unless helper && none(CachePaths.tail(helper))
      {at:AssociationGuard.span(ret),via:helper.name,empty:AssociationGuard.span(CachePaths.tail(helper))}
    end
    return unless AssociationGuard.call(list.body.body.last,:to_a)
    nonempty=producer.fetch("types").grep(/\A::Array\[::\w+\]\z/)
    return unless nonempty.one?
    {guard:guard.take(2),memo:cache.name,normal:nonempty.first,empty_returns:exits,
      guard_span:AssociationGuard.span(test.predicate),early:AssociationGuard.nodes(dispatch,Prism::ReturnNode).map { AssociationGuard.span(_1) }}
  end
end

if __FILE__==$PROGRAM_NAME
  root,index,proof,boot,out=ARGV
  ledger=JSON.parse(File.read(index))
  union=JSON.parse(File.read(proof))
  raise unless union["boot"]==ledger["boot"] && ledger["boot"]==Digest::SHA256.file(boot).hexdigest
  models=JSON.parse(File.read(boot))["models"].to_h { ["::"+_1["name"],_1] }
  groups=ledger["rows"].group_by { _1["site"].first }
  results=[]
  union["plans"].select { _1["memo"] }.each do |memo|
    owner,_,reader=memo["key"]
    selector=union["plans"].find { memo["deps"].include?(_1["key"]) }
    next unless selector && selector["deps"]
    producer=union["plans"].find { selector["deps"].include?(_1["key"]) }
    next unless producer
    file,sha=memo["edges"].first["site"]
    source=File.read("#{root}/#{file}")
    raise unless Digest::SHA256.hexdigest(source)==sha
    cl=Prism.parse(source).value.statements.body.grep(Prism::ClassNode).find { "::"+_1.constant_path.slice==owner }
    defs=cl.body.body.grep(Prism::DefNode).reject(&:receiver).to_h { [_1.name.to_s,_1] }
    path=EmptyYield.analyze(defs,producer,selector,memo)
    next unless path
    writes=AssociationGuard.nodes(cl,Prism::InstanceVariableWriteNode).select { _1.name==path[:memo] }
    next unless writes.all? { Prism::NilNode===_1.value || EmptyYield.none(_1.value) }
    element=path[:normal].delete_prefix("::Array[").delete_suffix("]")
    model=models.fetch(element)
    groups.each do |src,rows|
      next unless rows.any? { _1["candidates"]==[owner+"#"+reader] }
      text=File.read("#{root}/#{src}")
      raise unless rows.all? { _1["site"][1]==Digest::SHA256.hexdigest(text) }
      calls=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      tree=Prism.parse(text)
      raise unless tree.success?
      AssociationGuard.nodes(tree.value,Prism::IfNode).each do |arm|
        cond=EmptyYield.branch(arm)
        next unless cond && cond.take(2)==path[:guard] && cond.last
        check=CachePaths.direct(calls,arm.predicate.receiver,owner+"#"+cond.first.to_s)
        next unless check
        AssociationGuard.nodes(arm.statements,Prism::CallNode).each do |c|
          next unless %i[each map].include?(c.name) && !c.arguments && c.block && !c.safe_navigation?
          recv=c.receiver
          next unless AssociationGuard.call(recv,reader.to_sym) && recv.receiver&.slice==cond.last
          site=CachePaths.direct(calls,recv,owner+"#"+reader)
          next unless site
          ids=[sha,site["site"][1],"stable_mode","memo_origins","none_zero_yields","Array#"+c.name.to_s]
          next if ids.include?(ENV["REVOKE"])
          symbol=c.block.expression.unescaped if Prism::BlockArgumentNode===c.block && Prism::SymbolNode===c.block.expression
          column=model["attributes"].find { _1["name"]==symbol } if symbol
          results << {path:,check:,site:,ids:,host:c.name,span:AssociationGuard.span(c),symbol:,column:,
            candidate:column && element+"#"+symbol,possible_values:memo["types"],
            on_none:{yields:0,result:"empty array under records delegation"},
            on_materialized:{yield_type:element,result:c.name==:each ? path[:normal] : column && column["reads"] && "::Array[#{column["reads"]}]"}}
        end
      end
    end
  end
  File.write(out,JSON.pretty_generate({results:,inputs:[index,proof,boot].map { Digest::SHA256.file(_1).hexdigest },
    verified:false,rename:false,assumptions:["stable mode and receiver, single-threaded memo, no prior cross-mode writes, no extending or reloading none",
      "standard map/each, no nonlocal exits, persisted projected rows follow schema, no overriding reader"]}))
  p results.map { [_1[:host],_1[:on_materialized]] }
end
