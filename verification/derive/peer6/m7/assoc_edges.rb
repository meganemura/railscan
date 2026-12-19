require "prism"
require "digest"
require "json"
module AssocEdges
  module_function
  def pin(file,sha)
    raw = File.binread(file)
    raise file unless Digest::SHA256.hexdigest(raw) == sha
    raw
  end

  def extract(dir, members, associations)
    base = "verification/targets/lobsters/"
    data = ->(name,hash) { JSON.parse(pin("#{dir}/#{name}.json",hash)) }
    raise unless associations == data.call("assoc","34c8bad5e4c98d82d3d82d2e88f092769450372ad3ef5c2f8b55d248bc1b3737")
    sources = data.call("assoc_chain_sources","05ab40b913cf19acb8f31cf61ed73327ae9e8635d99cccaab4dc19c27268eb9f")
    pins = data.call("lobsters","e0b7b4a30828285fe1e9d426348e2ffc129ea44497ef2b2538fb00a57b2f8aa4")
    jobs = data.call("jobs","c6a9e61d292c80c4e4371d10ddcda87fb5f0ce4300b0b339e380fab31176d09d")
    types = {}
    members.each do |r|
      owner,name,side,ts = r.fetch("member")
      next unless side == "instance"
      key = "#{owner.delete_prefix('::')}##{name}"
      raise key if types.key?(key)
      types[key] = ts
    end
    edges = {}
    evidence = []
    locations = {}
    missing = []
    guards = {}
    result = ->(key) do
      ts = types[key]
      ts&.one? && ts.first[/\A\(\) -> ::([A-Z]\w*)\??\z/,1] || nil
    end
    record = ->(src,to,kind,node) do
      raise to unless types.key?(to)
      edges[src] |= [to]
      evidence << [src,to,kind,locations.fetch(src)[0],locations.fetch(src)[1] + node.location.start_offset,node.slice]
    end
    jobs.each do |job|
      raw = pin(base + job["path"],job["sha"])
      tree = Prism.parse(raw).value
      body = tree.statements.body.grep(Prism::ClassNode).find { |c| c.constant_path.slice == job["owner"] }.body.body
      node = body.grep(Prism::DefNode).find { |m| m.name.to_s == job["name"] }
      raise unless node.location.start_line == job["line"]
      sources << [nil, [JSON.generate([["::"+job["owner"],"instance",job["name"]],job["path"],job["sha"],
        [job["line"],node.location.start_offset,node.location.end_offset],0])], node.slice, nil]
      guards["#{job['owner']}##{job['name']}"] = job["guards"] - ["previously_new_record?"]
    end
    supers = []
    sources.each do |_,slots,text,_|
      (cls,side,name),path,sha,site,_ = JSON.parse(slots.first)
      owner = cls.delete_prefix("::")
      key = "#{owner}##{name}"
      raw = pin(base + path,sha)
      raise unless side == "instance" && raw.byteslice(site[1]...site[2]) == text
      parsed = Prism.parse(text)
      raise unless parsed.success?
      method = parsed.value.statements.body.fetch(0)
      raise unless method.name.to_s == name
      locations[key] = [path,site[1]]
      edges[key] = []
      params = method.parameters&.requireds || []
      args = types.fetch(key).first[/\A\(([^)]*)\)/,1].split(", ")
      raise unless args.size == params.size
      locals = params.zip(args).to_h { |n,t| [n.name,t.delete_prefix("::")] }
      parent = associations.find { |f| f["owner"] == owner && f["name"] == name }
      queue = [method.body]
      queue.each { |n| queue.concat(n.compact_child_nodes) }
      supers << key if queue.any? { |n| Prism::ForwardingSuperNode === n }
      infer = lambda do |n|
        case n
        when nil, Prism::SelfNode then owner
        when Prism::ConstantReadNode then "singleton(#{n.name})"
        when Prism::ForwardingSuperNode then parent&.fetch("target")
        when Prism::LocalVariableReadNode then locals[n.name]
        when Prism::ItLocalVariableReadNode then parent&.fetch("target")
        when Prism::CallNode
          recv = infer.call(n.receiver)
          result.call("#{recv}##{n.name}") if recv
        end
      end
      queue.grep(Prism::CallNode).each do |n|
        recv = infer.call(n.receiver)
        field = n.name
        reason = "send"
        if field == :association && Prism::SymbolNode === n.arguments&.arguments&.first
          field = n.arguments.arguments.first.unescaped
          reason = "reflection"
        end
        to = "#{recv}##{field}"
        if recv && types.key?(to)
          record.call(key,to,reason,n)
        else
          missing << [key,n.slice,recv,path,site[1]+n.location.start_offset,n.name.to_s]
        end
      end
      guards.fetch(key,[]).each { |g| raise g unless edges[key].include?("#{owner}##{g}") }
    end
    pins.each do |path,sha,_|
      next unless path.start_with?("app/models/")
      tree = Prism.parse(pin(base + path,sha))
      tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
        next unless Prism::StatementsNode === cls.body
        cls.body.body.grep(Prism::CallNode).each do |n|
          next unless n.name == :delegate && !n.receiver
          sym,opts = n.arguments.arguments
          next unless Prism::SymbolNode === sym
          key = "#{cls.constant_path.slice}##{sym.unescaped}"
          next unless types.key?(key)
          next unless Prism::KeywordHashNode === opts && opts.elements.one?
          option = opts.elements.first
          next unless option.key.unescaped == "to" && Prism::SymbolNode === option.value
          via = "#{cls.constant_path.slice}##{option.value.unescaped}"
          dest = "#{result.call(via)}##{sym.unescaped}"
          locations[key] = [path,0]
          edges[key] = []
          record.call(key,via,"delegate receiver",n)
          record.call(key,dest,"delegate result",n)
        end
      end
    end
    File.write("#{dir}/assoc_edges.json",JSON.generate({edges:,supers:,evidence:,missing:}))
    [edges,supers,missing]
  end
end
