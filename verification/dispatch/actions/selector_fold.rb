require_relative "attribute_super"
require_relative "cache_store_paths"

module SelectorFold
  extend self
  def branches(n)
    case n
    when Prism::ParenthesesNode
      branches(n.body)
    when Prism::StatementsNode
      n.body.size==1 ? branches(n.body.first) : [n]
    when Prism::IfNode
      return [n] unless Prism::ElseNode===n.subsequent
      branches(n.statements)+branches(n.subsequent.statements)
    else
      [n]
    end
  end

  def tokens(src)
    Prism.lex(src).value.map { _1.first.value }
  end

  def analyze(fn,defs,index,model)
    tail=CachePaths.tail(fn)
    return unless Prism::LocalVariableReadNode===tail
    list,*body,last=fn.body.body
    return unless Prism::LocalVariableWriteNode===list && Prism::ArrayNode===list.value
    acc=body.index { Prism::LocalVariableWriteNode===_1 && _1.name==tail.name }
    return unless acc && acc+1<body.size
    init,iter=body[acc,2]
    return unless Prism::HashNode===init.value && init.value.elements.empty? && Prism::CallNode===iter &&
      iter.name==:each && Prism::BlockNode===iter.block && Prism::LocalVariableReadNode===iter.receiver && iter.receiver.name==list.name
    k=iter.block.parameters&.parameters&.requireds&.first&.name
    return unless k
    h=tail.name
    pattern=<<~SRC
      #{list.name}.each do |#{k}|
        if #{k}.is_a?(Symbol)
          #{h}[#{k}] = send(#{k})
        elsif #{k}.is_a?(Hash)
          #{h}[#{k}.keys.first] = if #{k}.values.first.is_a?(Symbol)
            send(#{k}.values.first)
          else
            #{k}.values.first
          end
        end
      end
    SRC
    return unless tokens(iter.slice)==tokens(pattern.chomp)
    sends=AssociationGuard.nodes(iter,Prism::CallNode).select { _1.name==:send }.sort_by { _1.location.start_offset }
    sites=sends.map { CachePaths.lookup(index,_1) }
    return unless sites.size==2 && sites.all?
    owner="::"+model["name"]
    groups=[[],[]]
    unknown=[]
    values=[]
    edges=[]
    body.take(acc).each { unknown << ["selector input after initialization",_1.slice] }
    list.value.elements.each do |el|
      if Prism::SymbolNode===el
        groups[0] << el.unescaped
      elsif Prism::HashNode===el && el.elements.one? && Prism::AssocNode===el.elements.first && Prism::SymbolNode===el.elements.first.key
        branches(el.elements.first.value).each do |v|
          case v
          when Prism::SymbolNode
            groups[1] << v.unescaped
          when Prism::InterpolatedStringNode,Prism::StringNode
            values << "::String"
          else
            e=index[[*AssociationGuard.span(v),v.name.to_s]] if Prism::CallNode===v
            if e&.one? && e.first["candidates"].one? && ["::String","(::String | nil)"].include?(e.first["original"])
              edges << e.first
              values << "::String"
            else
              unknown << ["open selector or value",v.slice]
            end
          end
        end
      else
        unknown << ["open entry",el.slice]
      end
    end
    body.drop(acc+2).each do |w|
      if AssociationGuard.call(w,:[]=) && Prism::LocalVariableReadNode===w.receiver && w.receiver.name==h &&
          w.arguments.arguments.size==2 && Prism::SymbolNode===w.arguments.arguments.first
        e=CachePaths.lookup(index,w.arguments.arguments.last)
        if e && e["hold"].empty? && e["original"]=="::String"
          edges << e
          values << "::String"
          next
        end
      end
      unknown << ["unresolved write",w.slice]
    end
    ids=["Kernel#send","Array#each","Hash#values","Hash#keys","stable:"+owner]
    paths=groups.each_with_index.map do |names,i|
      readers=names.uniq.map do |name|
        attrs=model["attributes"].select { _1["name"]==name }
        local=defs.select { !_1.receiver && _1.name.to_s==name }
        ids << owner+"#"+name
        type=attrs.first["reads"] if attrs.one?
        wrapper=local.one? && AttributeSuper.match(local.first) && type=="::String"
        ids << "super:"+owner+"#"+name if wrapper
        valid=(local.empty? || wrapper) && %w[::String ::ActiveSupport::TimeWithZone bool ::Integer].include?(type)
        if valid
          values << type
        else
          unknown << ["unresolved reader",name]
        end
        {selector:name,attribute:attrs.first,lookup:!valid ? "unknown" : wrapper ? "override -> generated reader -> html_safe" : "generated reader"}
      end
      {site:sites[i],readers:,closed:false}
    end
    ids.concat(sites.flat_map { _1["dependencies"] })
    ids.concat(edges.flat_map { _1["dependencies"] })
    {paths:,edges:,conditional_coverage:unknown.empty?,ids:ids.uniq,unknown:,to:unknown.empty? && !values.empty? ? "::Hash[::Symbol, (#{(values.uniq.sort+['nil']).join(' | ')})]" : nil}
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  facts=JSON.parse(File.read(boot))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=[]
  ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
    next unless rows.count { _1["site"].last=="send" }>=2
    src=File.read("#{root}/#{path}")
    sha=Digest::SHA256.hexdigest(src)
    raise unless rows.all? { _1["site"][1]==sha } && facts.dig("inputs","files",path)==sha
    calls=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
    tree=Prism.parse(src)
    raise unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
      models=facts["models"].select { _1["path"]==path && _1["name"]==cl.constant_path.slice }
      next unless models.one?
      defs=cl.body.body.grep(Prism::DefNode)
      defs.each do |fn|
        key=["::"+models.first["name"],false,fn.name.to_s]
        next if fn.receiver || !table[key] || table[key]["result"]
        p=SelectorFold.analyze(fn,defs,calls,models.first)
        plans << p.merge(key:) if p
      end
    end
  end
  edits=plans.select { _1[:to] && !_1[:ids].include?(ENV["REVOKE"]) }.map { [_1[:key],nil,_1[:to]] }
  p edits,plans.map { _1[:unknown] }
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({plans:,edits:,verified:false,rename:false,boot:data["boot"],
    index:Digest::SHA256.file(index).hexdigest,assumptions:["standard each, send, is_a?, Hash and Symbol semantics, no alias escape",
      "stable model, no reader overrides except recorded wrappers, super reaches generated reader, html_safe yields String subtype",
      "column reads follow schema or nil, recorded direct result contracts remain valid"]}))
end
