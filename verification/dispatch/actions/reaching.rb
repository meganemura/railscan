# Small reaching-definition analysis for an initialized local. An arm
# without a write preserves the incoming value. A raising arm has no join.
module Reaching
  def reach(node,name,states)
    case node
    when nil then states
    when Prism::StatementsNode
      node.body.reduce(states) { |xs,stmt| reach(stmt,name,xs) }
    when Prism::IfNode
      return unless states && !node.predicate.breadth_first_search { |x| Prism::LocalVariableWriteNode === x }
      yes = reach(node.statements,name,states)
      no = reach(node.subsequent,name,states)
      yes && no && (yes | no)
    when Prism::ElseNode then reach(node.statements,name,states)
    when Prism::LocalVariableWriteNode
      return unless states && node.name == name && Prism::IntegerNode === node.value
      states.empty? ? [] : [node.location.start_offset]
    when Prism::CallNode
      return unless states && !node.receiver && !node.block && node.name == :raise
      @trace << ["exception",node.location.start_offset]
      []
    end
  end

  def numeric_join(n)
    return if @off.intersect?([:params,:to_i,:local,:raise])
    first,branch,last = n.body
    return unless n.body.size == 3 && Prism::LocalVariableWriteNode === first &&
      Prism::IfNode === branch && Prism::LocalVariableReadNode === last && first.name == last.name
    conv = first.value
    return unless Prism::CallNode === conv && conv.name == :to_i && !conv.arguments && !conv.block && !conv.safe_navigation?
    read = conv.receiver
    return unless Prism::CallNode === read && read.name == :[] && !read.block && !read.safe_navigation? &&
      read.arguments&.arguments&.one? && Prism::SymbolNode === read.arguments.arguments.first
    chain = params(read.receiver)
    return unless chain
    inspect_nested(n)
    return if branch.breadth_first_search { |x| Prism::BlockNode === x || Prism::MultiWriteNode === x }
    defs = reach(branch,first.name,[first.location.start_offset])
    return unless defs && !defs.empty?
    @trace << ["reaching",last.location.start_offset,defs]
    value(last,"::Integer",chain+["params","ordinary scalar to_i or exception","Kernel.raise","stable local"])
  end
end
