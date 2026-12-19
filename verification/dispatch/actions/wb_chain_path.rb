module ChainPath
  def self.inspect_exit(fn,owner,models,file)
    return unless Prism::StatementsNode===fn.body
    n=fn.body.body.last
    return unless Prism::CallNode===n
    nodes=[fn.body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    jump=nodes.find { _1.type.to_s.match?(/return|break|yield|rescue|ensure/) }
    if %i[tap each].include?(n.name) && Prism::BlockNode===n.block
      return {source:n.slice,receiver:n.receiver&.slice,reason:jump ? jump.type : :receiver_contract_missing}
    end
    return unless n.name==:== && !jump && !n.block && !n.safe_navigation? && models[owner]
    recv=n.receiver
    return unless ReaderPath.plain(recv) && Prism::SelfNode===recv.receiver
    decls=RBS::Parser.parse_signature(File.read(file)).last.select { _1.name.to_s=="::"+owner }
    methods=decls.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.kind==:instance && _1.name==recv.name }
    return unless methods.one? && methods.first.overloads.one?
    ret=methods.first.overloads.first.method_type.type.return_type
    targets=(RBS::Types::Union===ret ? ret.types : [ret]).map do |t|
      next "NilClass" if RBS::Types::Bases::Nil===t
      return unless RBS::Types::ClassInstance===t && t.name.absolute? && t.args.empty?
      key=t.name.to_s.delete_prefix("::")
      return unless models[key]
      key
    end
    return if targets.empty?
    {source:n.slice,receiver:recv.slice,type:"bool",targets:targets,contract:ret.to_s,
      ids:[Digest::SHA256.file(file).hexdigest,owner+"#"+recv.name.to_s,*targets.map { _1+"#==" }]}
  end
end
