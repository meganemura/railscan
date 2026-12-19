module MapPath
  def self.prove(n,nodes)
    return unless Prism::CallNode===n && n.name==:map && !n.arguments && !n.safe_navigation?
    return unless Prism::BlockNode===n.block && Prism::StatementsNode===n.block.body
    tail=n.block.body.body
    return unless tail.one? && Prism::InterpolatedStringNode===tail.first
    recv=n.receiver
    return unless ReaderPath.plain(recv) && !recv.receiver
    readers=nodes.grep(Prism::CallNode).select { |r| r.name==:attr_reader && !r.receiver &&
      r.arguments&.arguments&.any? { Prism::SymbolNode===_1 && _1.value==recv.name.to_s } }
    writes=nodes.grep(Prism::InstanceVariableWriteNode).select { _1.name.to_s=="@"+recv.name.to_s }
    return unless readers.one? && writes.one?
    init=nodes.grep(Prism::DefNode).select { _1.name==:initialize && Prism::StatementsNode===_1.body }
    return unless init.one? && init.first.body.body.include?(writes.first)
    rhs=writes.first.value
    return unless Prism::CallNode===rhs && rhs.name==:map && Prism::BlockNode===rhs.block && !rhs.safe_navigation?
    cast=rhs.receiver
    return unless Prism::CallNode===cast && cast.name==:Array && !cast.receiver && !cast.block
    {reader:readers.first.location.start_line,write:writes.first.slice,call:n.slice,
     ids:["Kernel#Array","Array#map","attr_reader:"+recv.name.to_s,"initialized stable array","ordinary interpolation"]}
  end
end
