require_relative "cache_store_paths"

root,index,proof,out=ARGV
ledger=JSON.parse(File.read(index))
window=JSON.parse(File.read(proof))
raise unless window["boot"]==ledger["boot"]
plans=[]
window["plans"].map { _1["route"] }.uniq.each do |route|
  query=route["query"]
  host=route["entry"]["original"].split("::")[0...-1].join("::")
  ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
    next unless path.start_with?("app/controllers/") && rows.any? { _1["candidates"]==[query.first+"."+query.last] }
    src=File.read("#{root}/#{path}")
    raise unless rows.all? { _1["site"][1]==Digest::SHA256.hexdigest(src) }
    calls=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
    tree=Prism.parse(src)
    raise unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
      defs=cl.body.body.grep(Prism::DefNode)
      defs.each do |fn|
        AssociationGuard.nodes(fn,Prism::CallNode).each do |format|
          next unless format.name==:html && Prism::BlockNode===format.block && Prism::StatementsNode===format.block.body
          assign,wrap,render=format.block.body.body.last(3)
          next unless Prism::InstanceVariableWriteNode===assign && AssociationGuard.call(render,:render)
          load_call=assign.value
          next unless AssociationGuard.call(load_call,:load_async) && Prism::CallNode===load_call.receiver
          scope=load_call.receiver
          seed=CachePaths.direct(calls,scope.receiver,query.first+"."+query.last)
          next unless seed && Prism::CallNode===wrap && !wrap.receiver
          helper=CachePaths.direct(calls,wrap,"::"+cl.constant_path.slice+"#"+wrap.name.to_s)
          methods=defs.select { !_1.receiver && _1.name==wrap.name }
          next unless helper && methods.one?
          tail=CachePaths.tail(methods.first)
          next unless Prism::InstanceVariableWriteNode===tail && tail.name==assign.name
          make=CachePaths.direct(calls,tail.value,host+".new")
          arg=tail.value.arguments.arguments.first if make
          next unless make && Prism::InstanceVariableReadNode===arg && arg.name==assign.name
          view=path.sub("app/controllers/","app/views/").sub(/_controller\.rb$/,"/#{fn.name}.html.erb")
          next unless File.file?("#{root}/#{view}")
          template=File.read("#{root}/#{view}")
          lines=template.lines.each_index.select { |i| template.lines[i].include?("#{arg.name}.#{route["source"]}(") }
          next if lines.empty?
          plans << {path:,action:fn.name,view:,view_sha:Digest::SHA256.hexdigest(template),lines:lines.map(&:succ),
            render:render.slice,slot:arg.name,edges:[seed,CachePaths.lookup(calls,scope),CachePaths.lookup(calls,load_call),helper,make],
            route:,holds:["template textual match only","scope and async preserve projection","constructor stores first argument unchanged",
              "same ivar reaches template, no filter or callback changes","external callers not covered"]}
        end
      end
    end
  end
end
File.write(out,JSON.pretty_generate({plans:,verified:false,rename:false}))
p plans.map { _1.values_at(:action,:view,:lines) }
