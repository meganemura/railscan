def partial_local(ts,states,out)
  catalog = []
  ts.each do |t|
    parents = Array(t["rendered_by"])
    next if parents.empty? || !t["default_render"].empty? || !t["code"]
    partial = t["path"].delete_prefix("app/views/").sub("/_","/").delete_suffix(".html.erb")
    %w[leaf book].each do |field|
      next unless Array(t["undeclared_locals"]).include?(field)
      edges = parents.map do |path|
        src = ts.find{|r|r["path"]==path}["code"]
        hits = []
        if src
          tree = Prism.parse("def render_template\n"+src+"\nend")
          raise unless tree.success?
          nodes = [tree.value]
          nodes.each{|n|nodes.concat(n.compact_child_nodes)}
          nodes.grep(Prism::CallNode).each do |c|
            next unless c.name==:render && !c.receiver && c.arguments
            args = c.arguments.arguments
            next unless Prism::StringNode===args.first && args.first.unescaped==partial
            kw = args.last
            valid = args.size==2 && Prism::KeywordHashNode===kw &&
              kw.elements.all?{|kv|Prism::AssocNode===kv && Prism::SymbolNode===kv.key}
            values = valid ? kw.elements.select{|kv|kv.key.unescaped==field}.map(&:value) : []
            hits << (values.one? && Prism::InstanceVariableReadNode===values.first && values.first.name.to_s=="@"+field)
          end
        end
        {parent:path,actions:states.fetch(path,[]).map{|r|r["ops"]},passes:hits.any? && hits.all?}
      end
      catalog << [t["path"],field,{parents:,edges:,book:field=="book"}]
    end
  end
  file = "#{out}/partial.json"
  cases = catalog.map(&:last)
  bad = cases.flat_map{|c|[c.merge(edges:c[:edges].drop(1)),c.merge(edges:c[:edges].map{|e|e.merge(actions:[])} )]}
  File.write(file,JSON.generate(cases+bad))
  log,ok = Open3.capture2e("lean","--run","#{__dir__}/PartialLocal.lean",file)
  raise log[0,300] unless ok.success?
  flags = JSON.parse(log.lines.last)
  raise if flags.drop(cases.size).any?
  accepted = {}
  catalog.zip(flags).each do |(path,field,d),yes|
    next unless yes
    actions = d[:parents].flat_map{|p|states.fetch(p).map{|r|r[:target] || r["target"]}}
    accepted[[path,field]] = actions.uniq
  end
  p accepted.keys
  File.write("#{out}/accepted.json",JSON.generate(accepted.to_a))
  accepted
end
