require_relative "correspond"
def pin(path,sha)
  bytes=File.binread(path)
  raise path unless Digest::SHA256.hexdigest(bytes)==sha
  bytes
end
class MintReplay < Replay
  def match(n,e)
    if Prism::CallNode===n && n.name==:transaction && n.block
      op,key,xs=e.fetch("node").fetch_values("op","arg","xs")
      raise unless !n.receiver && !n.arguments && !n.block.parameters && xs.size==3
      local=n.block.locals.map(&:to_s)
      binds=local.map{|x|{"node"=>{"op"=>"slot","arg"=>x,"xs"=>[]}}}
      raise unless op==(local.empty? ? "transaction" : "sendBlock") && xs[1]=={"node"=>{"op"=>"bind","arg"=>"","xs"=>binds}}
      site(n,key,n.name)
      match(:implicit,xs.first)
      match(n.block.body,xs.last)
    elsif Prism::UnlessNode===n || (Prism::CallNode===n && n.name==:raise)
      op,key,xs=e.fetch("node").fetch_values("op","arg","xs")
      if Prism::UnlessNode===n
        raise unless op=="if" && key.empty? && !n.else_clause
        children=[n.predicate,nil,n.statements]
      else
        raise unless op=="exception" && !n.receiver && !n.block
        site(n,key,n.name)
        children=n.arguments.arguments
      end
      raise unless children.length==xs.length
      children.zip(xs){|child,x|match(child,x)}
    else
      super
    end
  end
end
