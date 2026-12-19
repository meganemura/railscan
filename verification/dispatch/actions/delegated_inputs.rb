require_relative "cache_store_paths"

root,index,out=ARGV
ledger=JSON.parse(File.read(index))
delegates=[]
constructors=[]
ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
  next unless rows.any? { %w[delegate new].include?(_1["site"].last) }
  src=File.read("#{root}/#{path}")
  sha=Digest::SHA256.hexdigest(src)
  raise path unless rows.all? { _1["site"][1]==sha }
  calls=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
  tree=Prism.parse(src)
  raise path unless tree.success?
  AssociationGuard.nodes(tree.value,Prism::CallNode).each do |c|
    next unless c.name==:new && c.arguments
    edge=CachePaths.lookup(calls,c)
    next unless edge && edge["candidates"].one?
    constructors << [edge,c.arguments.arguments,calls]
  end
  tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
    next unless Prism::StatementsNode===cl.body
    init=cl.body.body.grep(Prism::DefNode).select { _1.name==:initialize && !_1.receiver }
    next unless init.one? && Prism::StatementsNode===init.first.body && init.first.parameters
    params=init.first.parameters.requireds.map(&:name)
    cl.body.body.grep(Prism::CallNode).each do |c|
      next unless AssociationGuard.call(c,:delegate) && !c.receiver && c.arguments
      *names,opts=c.arguments.arguments
      next unless names.all? { Prism::SymbolNode===_1 } && Prism::KeywordHashNode===opts && opts.elements.one?
      opt=opts.elements.first
      next unless Prism::AssocNode===opt && Prism::SymbolNode===opt.key && opt.key.unescaped=="to" &&
        Prism::SymbolNode===opt.value && opt.value.unescaped.start_with?("@")
      slot=opt.value.unescaped
      writes=init.first.body.body.grep(Prism::InstanceVariableWriteNode).select { _1.name.to_s==slot }
      next unless writes.one? && Prism::LocalVariableReadNode===writes.first.value
      position=params.index(writes.first.value.name)
      next unless position
      delegates << {owner:"::"+cl.constant_path.slice,slot:,position:,names:names.map(&:unescaped),
        path:,sha:,span:AssociationGuard.span(c),definition:CachePaths.lookup(calls,c)}
    end
  end
end
delegates.each do |d|
  d[:entries]=constructors.filter_map do |edge,args,calls|
    next unless edge["candidates"]==[d[:owner]+".new"]
    arg=args[d[:position]]
    dynamic=args.any? { Prism::SplatNode===_1 || Prism::ForwardingArgumentsNode===_1 }
    input=CachePaths.lookup(calls,arg) unless dynamic
    {edge:,argument:arg&.slice,input:,unknown:dynamic || !input || input["original"]=="untyped" || !input["hold"].empty?}
  end
end
File.write(out,JSON.pretty_generate({delegates:,boot:ledger["boot"],index:Digest::SHA256.file(index).hexdigest,
  closed:false,rename:false,holds:["external constructors, indirect allocation, splats, ivar changes and runtime delegate identity"]}))
p delegates.map { [_1[:owner],_1[:names],_1[:entries].size,_1[:entries].count { |e| e[:unknown] }] }
