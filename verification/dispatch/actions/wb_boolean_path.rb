# Success of an && prefix refines local variables only along its true edge.
module BooleanPath
  def self.prove(n, strings, edges)
    if edges.empty? && Prism::AndNode===n
      nodes=[n]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      return false if nodes.any? { _1.type.to_s.match?(/write|target|return|block_node|yield|rescue/) }
    end
    if Prism::AndNode===n
      return prove(n.left,strings,edges) && prove(n.right,strings,edges)
    end
    return false unless Prism::CallNode===n && !n.safe_navigation? && !n.block && n.receiver
    recv=n.receiver
    args=n.arguments&.arguments || []
    contract=case n.name
    when :is_a?
      return false unless Prism::LocalVariableReadNode===recv && args.size==1 && args.first.slice=="String"
      strings[recv.name]=n.location.start_offset
      "Kernel#is_a?(::String)"
    when :start_with?, :match?
      return false unless Prism::LocalVariableReadNode===recv && strings.key?(recv.name)
      "String##{n.name}@#{strings[recv.name]}"
    when :present?
      "ActiveSupport#present?"
    when :!
      "BasicObject#!"
    when :secure_compare
      return false unless recv.slice=="ActiveSupport::SecurityUtils" && args.size==2
      "ActiveSupport::SecurityUtils.secure_compare"
    else
      return false
    end
    edges << {offset:n.location.start_offset,source:n.slice,contract:contract,requires_true:edges.size}
    true
  end
end
