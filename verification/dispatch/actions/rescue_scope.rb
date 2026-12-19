require "prism"
# Catch witnesses for a deliberately narrow fragment. Ignore enclosing
# catches across deferred bodies and across the rescue/else/ensure arms.
module RescueScope
  def self.walk(node,owner=nil,handler=nil,&visit)
    case node
    when Prism::DefNode
      walk(node.body,node.name.to_s,nil,&visit) if node.body
      return
    when Prism::BlockNode,Prism::LambdaNode,Prism::ClassNode,Prism::ModuleNode,Prism::SingletonClassNode
      handler=nil
      owner=nil
    when Prism::BeginNode
      r=node.rescue_clause
      plain=r && r.exceptions.empty? && !r.reference && !r.statements && !r.subsequent && !node.ensure_clause
      node.compact_child_nodes.each do |child|
        witness=plain && child.equal?(node.statements) ? r.location.start_line : nil
        walk(child,owner,witness,&visit)
      end
      return
    when Prism::CallNode
      yield node,owner,handler
    end
    node.compact_child_nodes.each{|c|walk(c,owner,handler,&visit)}
  end
end
