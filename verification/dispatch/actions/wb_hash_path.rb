module HashPath
  def self.inspect_exit(fn,nodes)
    return unless Prism::StatementsNode===fn.body
    call=fn.body.body.last
    return unless Prism::CallNode===call && !call.block && !call.safe_navigation?
    if call.name==:compact && Prism::HashNode===call.receiver && !call.arguments
      pairs=call.receiver.elements
      return unless pairs.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key }
      return {reason:"unknown values before nil filtering",keys:pairs.map { _1.key.value },source:call.slice}
    end
    if call.name==:update! && Prism::LocalVariableReadNode===call.receiver
      return {reason:"open incoming argument",receiver:call.receiver.slice,source:call.slice}
    end
    return unless fn.body.body.one? && call.name==:fetch && Prism::ConstantReadNode===call.receiver
    args=call.arguments&.arguments
    return unless args&.size==2 && Prism::InstanceVariableReadNode===args.first && Prism::SymbolNode===args.last
    assignments=nodes.grep(Prism::ConstantWriteNode).select { _1.name==call.receiver.name }
    return unless assignments.one?
    frozen=assignments.first.value
    return unless ReaderPath.plain(frozen) && frozen.name==:freeze && Prism::HashNode===frozen.receiver
    pairs=frozen.receiver.elements
    return unless pairs.all? { Prism::AssocNode===_1 && Prism::SymbolNode===_1.key && Prism::SymbolNode===_1.value }
    {source:call.slice,type:"::Symbol",hit:pairs.map { _1.value.value }.uniq,miss:args.last.value,
      ids:[call.receiver.slice,"Hash#fetch","Hash#freeze"],definition:assignments.first.location.start_line}
  end
end
