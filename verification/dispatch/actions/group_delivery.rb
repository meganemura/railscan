require_relative "cache_store_paths"
module GroupDelivery
  extend self
  def column(model,name)
    attrs=model["attributes"].select { _1["name"]==name }
    return unless attrs.size==1 && attrs.first["reads"]=="::Integer"
    attrs.first["null"] ? "::Integer?" : "::Integer"
  end

  def query(fn,index,models)
    return unless Prism::StatementsNode===fn.body
    c=fn.body.body.last
    return unless Prism::CallNode===c && !c.safe_navigation?
    returns=AssociationGuard.nodes(fn,Prism::ReturnNode)
    default=false
    if c.name==:tap
      return unless Prism::BlockNode===c.block && c.block.body&.slice=="it.default = 0" &&
        returns.size==1 && returns.first.arguments&.slice=="Hash.new(0)"
      default=true
      c=c.receiver
    elsif returns.any?
      return
    end
    return unless Prism::CallNode===c && !c.safe_navigation?
    if c.name==:count && !c.block && !default
      row=CachePaths.lookup(index,c)
      if row && row["hold"].empty? && row["candidates"].size==1
        match=row["candidates"].first.match(/\A(::\w+)::ActiveRecord_(Relation|Associations_CollectionProxy)#count\z/)
        if match && models[match[1]] && Prism::CallNode===c.receiver &&
           !AssociationGuard.nodes(c.receiver,Prism::CallNode).any? { %i[group regroup].include?(_1.name) }
          return {type:"::Integer",edges:[row],ids:[match[0],"ungrouped:"+match[1]]}
        end
      end
    end
    group=c.receiver
    group=group.receiver if AssociationGuard.call(group,:order)
    return unless AssociationGuard.call(group,:group)
    row=CachePaths.lookup(index,group)
    return unless row && row["hold"].empty? && row["candidates"].size==1
    match=row["candidates"].first.match(/\A(::\w+)::ActiveRecord_Relation#group\z/)
    return unless match && (model=models[match[1]])
    name=match[1]
    args=group.arguments&.arguments
    return unless args
    ids=[match[0],"group-result:"+name,c.name.to_s]
    type=case c.name
    when :count
      return unless default && !c.arguments && !c.block && args.size==1 && Prism::SymbolNode===args.first
      col=args.first.unescaped
      kt=column(model,col) or return
      ids << "column:#{name}.#{col}"
      "::Hash[#{kt}, ::Integer]"
    when :group_by
      return if default || c.arguments || !(Prism::BlockArgumentNode===c.block) || !(Prism::SymbolNode===c.block.expression)
      col=c.block.expression.unescaped
      return unless args.any? { Prism::SymbolNode===_1 && _1.unescaped==col }
      kt=column(model,col) or return
      ids << "reader:#{name}##{col}"
      "::Hash[#{kt}, ::Array[#{name}]]"
    when :first
      return if default || c.arguments || c.block
      name+"?"
    else return
    end
    {type:,ids:,edges:[row,CachePaths.lookup(index,c)],group:args.map(&:slice)}
  end

  def mail(fn,index,ns,mailers)
    c=CachePaths.tail(fn)
    return unless AssociationGuard.call(c,:deliver_now) && !c.arguments
    send=CachePaths.direct(index,c,"::ActionMailer::MessageDelivery#deliver_now")
    action=c.receiver
    return unless send && Prism::CallNode===action && Prism::ConstantReadNode===action.receiver
    name=action.receiver.slice
    target="::#{name}.#{action.name}"
    edge=CachePaths.direct(index,action,target)
    return unless edge && ns[name] && ns[name]["mailer_actions"].count { _1["name"]==action.name.to_s }==1
    chain=[]
    while name!="ActionMailer::Base"
      return unless ns[name] && mailers[name] && !chain.include?(name)
      chain << name
      name=ns[name]["superclass"]
    end
    terminal=mailers[chain.first].body.body.grep(Prism::DefNode).select { !_1.receiver && _1.name==action.name }
    return unless terminal.size==1 && AssociationGuard.call(CachePaths.tail(terminal.first),:mail)
    events=chain.flat_map do |host|
      AssociationGuard.nodes(mailers.fetch(host),Prism::CallNode).select { |n|
        %i[rescue_from before_deliver around_deliver after_deliver before_action after_action around_action].include?(n.name)
      }.map { |n| [host,n.name.to_s,n.receiver&.slice,n.location.start_line] }
    end
    return if events.any? { |_,op,recv,_| op.end_with?("_deliver") || (op=="rescue_from" && recv!="ActionMailer::MailDeliveryJob") }
    {type:"::Mail::Message",edges:[send,edge],chain:,events:,ids:[target,"deliver_now","message.deliver"]+chain}
  end

  def derive(root,ledger,table,facts)
    ns=facts["namespaces"].to_h { [_1["name"],_1] }
    models=facts["models"].to_h { ["::"+_1["name"],_1] }
    mailers={}
    sources={}
    facts["inputs"]["files"].each do |path,sha|
      next unless path.start_with?("app/mailers/") && path.end_with?(".rb")
      src=File.read("#{root}/#{path}")
      raise path unless Digest::SHA256.hexdigest(src)==sha
      tree=Prism.parse(src)
      raise unless tree.success?
      tree.value.statements.body.grep(Prism::ClassNode).each do |c|
        name=c.constant_path.slice
        raise name if mailers.key?(name)
        mailers[name]=c
        sources[name]=[path,sha]
      end
    end
    plans=[]
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      next unless rows.any? { |r| %w[count group deliver_now].include?(r["site"].last) }
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless rows.all? { _1["site"][1]==sha }
      tree=Prism.parse(src)
      raise path unless tree.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
        next unless cl.body && Prism::ConstantReadNode===cl.constant_path
        cl.body.body.grep(Prism::DefNode).each do |fn|
          next if fn.receiver && !(Prism::SelfNode===fn.receiver)
          key=["::"+cl.constant_path.slice,!!fn.receiver,fn.name.to_s]
          next unless table[key] && !table[key]["result"]
          plan=query(fn,index,models) || mail(fn,index,ns,mailers)
          next unless plan
          plan[:sources]=sources.slice(*plan[:chain]) if plan[:chain]
          plans << plan.merge(key:,path:,sha:)
        end
      end
    end
    plans
  end
end
if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=GroupDelivery.derive(root,ledger,table,JSON.parse(File.read(boot)))
  edits=[]
  plans.each do |p|
    next if p[:ids].include?(ENV["REVOKE"])
    edits << [p[:key],p[:param],p[:type]]
  end
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,edits:,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["lookup and boot stable; sync relation, no hidden default groups, async, extra group or projection change",
      "ordinary stored column types, no mutation or overridden relation methods; group_by invokes indicated reader",
      "action builds Mail::Message; delivery callbacks preserve result, no abort or handled errors, interceptors and delivery overrides preserve self"]}))
  p edits
end
