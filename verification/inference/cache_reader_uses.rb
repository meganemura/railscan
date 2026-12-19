require_relative "record_cache_edges"

module CacheReaderUses
  module_function
  # Count explicit constant sends. Unknown aliases and reflection remain obligations.
  def classify(site,parent,scope,attrs)
    node = site
    trail = []
    loop do
      p = parent[node]
      if Prism::CallNode === p && p.receiver.equal?(node) && !p.arguments && !p.block && attrs.include?(p.name.to_s)
        trail << p.name
        node = p
      elsif Prism::OrNode === p && p.left.equal?(node) && p.right.slice=="[]"
        node = p
      else
        break
      end
    end
    p = parent[node]
    if Prism::LocalVariableWriteNode === p && p.value.equal?(node)
      name = p.name
      owner = scope.fetch(p)
      refs = scope.select { |n,o| o.equal?(owner) && n.respond_to?(:name) && n.name==name && n.type.to_s.start_with?("local_variable_") }.keys
      return [:hold,trail] unless refs.count { !(Prism::LocalVariableReadNode === _1) }==1
      reads = refs.grep(Prism::LocalVariableReadNode)
      return [:hold,trail] if reads.empty?
      uses = reads.map do |read|
        next [:hold,[]] if read.location.start_offset<p.location.end_offset
        classify(read,parent,scope,attrs)
      end
      return [uses.all? { _1.first==:consumer } ? :consumer : :hold,trail,uses]
    end
    if Prism::CallNode === p && p.receiver.equal?(node) && p.name==:include? && !p.block
      return [:consumer,trail,:include?]
    end
    if Prism::ArgumentsNode === p && Prism::CallNode === parent[p] && %i[assert_equal assert_not_includes assert_empty].include?(parent[p].name)
      return [:consumer,trail,parent[p].name]
    end
    if Prism::StatementsNode === p && p.body.last.equal?(node) && Prism::BlockNode === parent[p] &&
       Prism::CallNode === parent[parent[p]] && parent[parent[p]].name==:times &&
       Prism::IntegerNode === parent[parent[p]].receiver
      return [:discard,trail]
    end
    [:hold,trail]
  end

  def inventory(src,owner,attrs)
    tree = Prism.parse(src)
    raise unless tree.success?
    q = [tree.value]
    parent = {}
    scope = {tree.value=>tree.value}
    q.each do |n|
      n.compact_child_nodes.each do |child|
        parent[child] = n
        scope[child] = case child
        when Prism::DefNode, Prism::BlockNode, Prism::LambdaNode then child
        else scope.fetch(n)
        end
        q << child
      end
    end
    scope.keys.each do |n|
      next unless n.type.to_s.start_with?("local_variable_") && n.respond_to?(:depth)
      n.depth.times { scope[n] = scope.fetch(parent.fetch(scope.fetch(n))) }
    end
    q.grep(Prism::CallNode).filter_map do |call|
      next unless call.receiver&.slice==owner && %i[all match].include?(call.name)
      [call.location.start_line,call.name,*classify(call,parent,scope,attrs)]
    end
  end
end

if $PROGRAM_NAME==__FILE__
  app,ledger,cache,out = ARGV
  data = JSON.parse(File.read(ledger))
  map = JSON.parse(File.read(cache))
  raise unless map["boot"]==data["boot"] && map["source"]==data["sources"].fetch(map["path"])
  row = data["evidence"].find { _1.dig("origin","document_flow","path")==map["path"] && _1.dig("origin","record") } or raise
  attrs = row["origin"]["record"]["fields"].keys
  owner = row["key"].first
  report = {}
  data["sources"].each do |path,sha|
    src = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(src)==sha
    next unless src.include?(owner)
    unless path.end_with?(".rb")
      report[path]=[["unparsed",nil,:hold]] if src.match?(/#{owner}\s*\.\s*(?:match|all)\b/)
      next
    end
    uses = CacheReaderUses.inventory(src,owner,attrs)
    report[path] = uses unless uses.empty?
  end
  File.write(out,JSON.pretty_generate({uses:report,ledger:Digest::SHA256.file(ledger).hexdigest,
    cache:Digest::SHA256.file(cache).hexdigest,open:"explicit constant receiver only; test assertion and include? side effects, reflection, aliasing, hidden writes and reentry unproven"}))
  p report
end
