module JoinPath
  def self.paths(n,owner,models,guards=[])
    if Prism::IfNode===n
      return unless n.statements
      left=paths(n.statements.body.last,owner,models,guards+[[n.predicate.slice,true]])
      right=n.subsequent
      return if right && !(Prism::ElseNode===right && right.statements)
      other=paths(right&.statements&.body&.last,owner,models,guards+[[n.predicate.slice,false]])
      return left && other && left+other
    end
    emit=lambda { |type,id| [{guards:guards,source:n&.slice,type:type,id:id,offset:n&.location&.start_offset}] }
    return emit.call("nil","implicit nil") unless n
    return emit.call("::String","literal") if Prism::StringNode===n
    return unless Prism::CallNode===n && !n.block
    if n.name==:! && !n.safe_navigation?
      return emit.call("bool","BasicObject#!")
    elsif n.name==:hexdigest && n.receiver&.slice=="ActiveSupport::Digest" && !n.safe_navigation?
      return emit.call("::String","ActiveSupport::Digest.hexdigest")
    end
    return unless owner && models[owner] && n.name==:update_column
    target=owner
    if (recv=n.receiver)
      return unless Prism::CallNode===recv && !recv.receiver && !recv.arguments && !recv.block
      matches=models[owner]["associations"].select { |a| a["name"]==recv.name.to_s }
      a=matches.first
      return unless matches.one? && a["macro"]=="belongs_to" && !a["held"] && models[a["model"]]
      target=a["model"]
    end
    result=emit.call("bool","ActiveRecord::Persistence#update_column")
    result.first[:receiver]=target
    result.first[:via]=recv&.slice
    result+=emit.call("nil","safe navigation") if n.safe_navigation?
    result
  end
end
