require_relative "normalization_image"

# Map source obligations to DatedFields. Not a proof of runtime frame conditions.
module RecordCacheEdges
  module_function
  def span(n)
    [n.location.start_offset,n.location.end_offset,n.location.start_line,Digest::SHA256.hexdigest(n.slice)]
  end

  def match(src,flow,row)
    tree = Prism.parse(src)
    return unless tree.success?
    cls = tree.value.statements.body.first
    return unless Prism::ClassNode === cls && cls.constant_path.slice==row["key"].first
    methods = cls.body.body.grep(Prism::SingletonClassNode).select { Prism::SelfNode === _1.expression }
      .flat_map { _1.body.body.grep(Prism::DefNode) }.reject(&:receiver)
    return unless methods.map(&:name).uniq.size==methods.size
    cache,_,resolve,build,normal = flow.fetch("chain").map { |name| methods.find { _1.name.to_s==name } }
    return unless [cache,resolve,build,normal].all? { _1 && Prism::StatementsNode === _1.body }
    image = NormalizationImage.evidence(normal,row,normal_string:true,ordinary_array:true) or return
    guard,map,select,path,reject,optional,record = normal.body.body
    return unless reject.statements.body.size==2 && reject.statements.body.first.slice.match?(/\ARails\.logger\.warn\("[^"]*#\{\w+\.inspect\}"\)\z/)
    return unless record.elements.size==4 && image[:fields].values.sort==%w[::String ::String ::Array[::String] ::Array[::String]?].sort
    return unless build.body.body.one? && build.parameters.requireds.one?
    input = build.parameters.requireds.first.name
    return unless build.body.slice.match?(/\AArray\(#{input}\)\.filter_map \{ \|(\w+)\| #{normal.name}\(\1\) \}\.map \{ \|(\w+)\| new\(\*\*\2\) \}\.freeze\z/)
    return unless resolve.body.body.size==3 && resolve.parameters.requireds.one?
    packet = resolve.parameters.requireds.first.name
    _,join,wrap = resolve.body.body
    return unless Prism::LocalVariableWriteNode === join
    struct = wrap.slice[/\A(\w+)\.new\(#{packet}, #{join.name}, #{build.name}\(#{join.name}\)\)\.freeze\z/,1] or return
    return unless cls.body.body.one? { _1.slice=="#{struct} = Struct.new(:source, :entries, :providers)" }
    return unless cache.body.body.size==4
    source,read,write,tail = cache.body.body
    return unless Prism::LocalVariableWriteNode === source && Prism::ArrayNode === source.value &&
      Prism::LocalVariableWriteNode === read && Prism::InstanceVariableReadNode === read.value && source.name!=read.name
    slot = read.value.name
    return unless write.slice=="#{read.name} = #{slot} = #{resolve.name}(#{source.name}) unless #{read.name}&.source == #{source.name}"
    return unless Prism::LocalVariableReadNode === tail && tail.name==read.name
    nodes = [cls]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return unless nodes.count { |n| n.type.to_s.start_with?("instance_variable_") &&
      n.type!=:instance_variable_read_node && n.name==slot }==1
    return if nodes.grep(Prism::CallNode).any? { %i[instance_variable_set remove_instance_variable].include?(_1.name) }
    {851000=>{guard:span(guard),hostRun:span(map),selected:span(select),pathRun:span(path),
      nonempty_and_pathOk:span(reject),optional:span(optional),fields:record.elements.to_h { [_1.key.unescaped,span(_1.value)] }},
     851001=>{retain:span(build.body.body.first.receiver.receiver.block),ctor:span(build.body.body.first.receiver.block),freeze:span(build.body)},
     851002=>{source_non_nil:span(source),prior:span(read),replace:span(write),hit_return:span(tail),batch:span(wrap)}}
  end
end

if $PROGRAM_NAME==__FILE__
  app,ledger,image,peer,out = ARGV
  data = JSON.parse(File.read(ledger))
  proof = JSON.parse(File.read(image))
  raise unless proof["ledger"]==Digest::SHA256.file(ledger).hexdigest
  row = data["evidence"].find { _1["key"]==proof["image"]["key"] } or raise
  flow = row["origin"]["document_flow"]
  path = flow.fetch("path")
  src = File.read(File.join(app,path))
  raise unless Digest::SHA256.hexdigest(src)==data["sources"][path]
  edges = RecordCacheEdges.match(src,flow,row) or raise
  prior = File.read(peer)
  raise unless edges.keys.all? { prior.include?("add.call(#{_1},[]") }
  File.write(out,JSON.pretty_generate({path:,source:data["sources"][path],boot:data["boot"],
    image:Digest::SHA256.file(image).hexdigest,peer:Digest::SHA256.file(peer).hexdigest,edges:,
    open:["ordinary dispatch and conversion contracts","all retained constructor calls covered",
      "initial cold state, no reentry or external writes, stable input and no mutation through escaped aliases",
      "freeze is shallow; no claim about deep immutability"]}))
  p edges.transform_values { _1.keys }
end
