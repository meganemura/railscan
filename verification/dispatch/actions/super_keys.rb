require_relative "cache_store_paths"

def serializer_keys(root,index)
ledger=JSON.parse(File.read(index))
rows=ledger.fetch("rows")
plans=[]
target="::ActiveModel::Serializers::JSON#as_json"
rows.select { _1["node"]=="super" && _1["candidates"]==[target] }.each do |edge|
  path,sha,a,b,name=edge.fetch("site")
  owner=edge.fetch("receiver")
  source=File.read("#{root}/#{path}")
  raise unless Digest::SHA256.hexdigest(source)==sha
  tree=Prism.parse(source)
  raise unless tree.success?
  cl=tree.value.statements.body.grep(Prism::ClassNode).select { "::"+_1.constant_path.slice==owner }
  next unless cl.one?
  defs=cl.first.body.body.grep(Prism::DefNode).select { !_1.receiver && _1.name.to_s==name }
  next unless defs.one?
  fn=defs.first
  tail=CachePaths.tail(fn)
  next unless Prism::LocalVariableReadNode===tail
  slot=tail.name
  writes=fn.body.body.grep(Prism::LocalVariableWriteNode).select { _1.name==slot }
  next unless writes.one?
  parent=writes.first.value
  next unless Prism::SuperNode===parent && !parent.block
  loc=parent.location
  next unless [a,b].flat_map { _1.values_at("line","column") }==[loc.start_line,loc.start_column,loc.end_line,loc.end_column]
  args=parent.arguments&.arguments
  next unless args&.one? && Prism::KeywordHashNode===args.first && args.first.elements.one?
  opt=args.first.elements.first
  next unless Prism::AssocNode===opt && Prism::SymbolNode===opt.key && opt.key.unescaped=="only"
  uses=AssociationGuard.nodes(fn,Prism::Node).select { _1.respond_to?(:name) && _1.name==slot }
  edits=AssociationGuard.nodes(fn,Prism::CallNode).select { |c|
    AssociationGuard.call(c,:[]=) && Prism::LocalVariableReadNode===c.receiver &&
      c.receiver.name==slot && c.arguments.arguments.size==2 && Prism::SymbolNode===c.arguments.arguments.first
  }
  next unless edits.any? && (uses-[tail,writes.first,*edits.map(&:receiver)]).empty?
  keys=edits.map { _1.arguments.arguments.first.unescaped }
  ids=edge.fetch("dependencies")+["serializer.string_keys","hash.symbol_write","boot:"+ledger.fetch("boot")]
  next if ids.include?(ENV["REVOKE"])
  yield(fn,opt.value,edits,edge,ids) if block_given?
  plans << {key:[owner,false,name],edge:,ids:,possible_symbol_keys:keys,
    partial:"::Hash[(::String | ::Symbol), untyped]",unknown:"values, conditional key presence and runtime ancestor closure"}
end
plans
end

if __FILE__==$PROGRAM_NAME
root,index,out=ARGV
plans=serializer_keys(root,index)
File.write(out,JSON.pretty_generate({plans:,verified:false,rename:false,counted:false,
  assumptions:["stable super chain to ActiveModel JSON, only: with standard string keys and ordinary root",
    "standard Hash, no binding escape, alias mutation or nonlocal exits"]}))
p plans.map { _1[:key] }
end
