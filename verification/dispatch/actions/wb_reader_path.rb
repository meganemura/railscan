module ReaderPath
  def self.plain(n)
    Prism::CallNode===n && !n.arguments && !n.block && !n.safe_navigation?
  end

  def self.prove(n,host,models)
    model=models[host] or return
    if Prism::CallNode===n && n.name==:== && !n.block && !n.safe_navigation?
      recv=n.receiver
      if Prism::SelfNode===recv
        targets=[host]
      elsif plain(recv) && Prism::SelfNode===recv.receiver
        matches=model["associations"].select { _1["name"]==recv.name.to_s }
        a=matches.first
        return unless matches.one? && a["macro"]=="belongs_to" && !a["held"] && models[a["model"]]
        targets=[a["model"],"NilClass"]
      else
        return
      end
      return ["bool",targets.map { _1+"#==" },[recv.slice,targets]]
    end
    if Prism::OrNode===n && Prism::StringNode===n.right
      left=n.left
      return unless plain(left) && left.name==:presence
      op=left.receiver
      deps=["Object#presence"]
      branches=["truthy: "+op.slice,"falsey: "+n.right.slice]
    elsif Prism::CallNode===n && n.attribute_write? && Prism::SelfNode===n.receiver &&
          !n.safe_navigation? && !n.block && n.arguments&.arguments&.one?
      op=n.arguments.arguments.first
      deps=[host+"#"+n.name.to_s]
      branches=["assignment returns RHS"]
    else
      return
    end
    return unless plain(op) && op.name==:parameterize
    read=op.receiver
    return unless plain(read) && !read.receiver
    attrs=model["attributes"].select { _1["name"]==read.name.to_s }
    return unless attrs.one? && attrs.first["reads"]=="::String"
    ["::String",deps+["String#parameterize",host+"#"+read.name.to_s],branches]
  end
end
