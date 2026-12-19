require_relative "forward_catalog"
def refs(t)
  found=[]
  stack=[t]
  stack.each do |node|
    if RBS::Types::Alias===node
      raise unless node.args.empty?
      found<<node.name.to_s
    end
    node.each_type{|child|stack<<child}
  end
  found.uniq.sort
end
def alias_snapshot(b,entries)
  entries.map do |e|
    site,owner,singleton,name,_=JSON.parse(e.fetch(:key))
    id=RBS::TypeName.parse(owner)
    m=(singleton ? b.build_singleton(id) : b.build_instance(id)).methods.fetch(name.to_sym)
    raise unless m.method_types.map(&:to_s)==e.fetch(:branches)
    roots=m.method_types.flat_map{|t|refs(t)}.uniq.sort
    graph={}
    queue=roots.dup
    queue.each do |key|
      next if graph.key?(key)
      decl=b.env.type_alias_decls.fetch(RBS::TypeName.parse(key)).decl
      raise unless decl.type_params.empty?
      edges=refs(decl.type)
      graph[key]={name:key,body:decl.type.to_s,edges:edges}
      queue.concat(edges)
    end
    {site:site,key:e.fetch(:key),roots:roots,nodes:graph.values}
  end
end
