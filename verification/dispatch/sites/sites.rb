require "prism"
require "digest"
require "json"

# Inventory only. A literal strategy name does not establish its lookup,
# resulting class, lifetime, or the effective method on the object.
module Sites
  module_function
  def span(n)
    [n.location.start_line,n.location.start_offset,n.location.end_offset]
  end
  def index(src)
    root = Prism.parse(src)
    return unless root.success?
    nodes = [root.value]
    parents = {}.compare_by_identity
    nodes.each do |n|
      n.compact_child_nodes.each { |c| parents[c] = n; nodes << c }
    end
    [nodes,parents]
  end
  def scopes(n,p)
    path = []
    path << n while (n = p[n])
    path
  end
  def origin(n,nodes,p)
    r = n.receiver
    return [r,[]] if Prism::CallNode === r
    return [nil,[]] unless Prism::LocalVariableReadNode === r
    chain = scopes(n,p)
    it = chain.find { |x| Prism::BlockNode === x && p[x]&.respond_to?(:name) && p[x].name == :it }
    return [nil,[]] unless it && Prism::StatementsNode === it.body
    inside = nodes.select { |x| x.location.start_offset >= it.location.start_offset &&
      x.location.end_offset <= it.location.end_offset }
    writes = inside.select { |x| x.respond_to?(:name) && x.name == r.name &&
      !(Prism::LocalVariableReadNode === x) }
    return [nil,[]] unless writes.one? && Prism::LocalVariableWriteNode === writes.first
    assign = writes.first
    return [nil,[]] unless p[assign].equal?(it.body) && assign.location.end_offset < r.location.start_offset
    captures = chain.take_while { !_1.equal?(it) }.grep(Prism::BlockNode)
    return [nil,[]] unless r.depth == captures.size
    [assign.value,captures.map { |x| [p[x].type,p[x].respond_to?(:name) ? p[x].name : nil,span(x)] }]
  end
  def site(n,nodes,p)
    origin,captures = origin(n,nodes,p)
    data = {selector:n.name,position:span(n),message:[n.message_loc.start_offset,n.message_loc.end_offset],
      receiver:n.receiver&.type,captures:,origin:origin && span(origin)}
    return data unless Prism::CallNode === origin && !origin.receiver && !origin.block &&
      [:create,:build,:build_stubbed].include?(origin.name)
    args = origin.arguments&.arguments || []
    return data unless Prism::SymbolNode === args.first
    # Only a candidate predecessor. Nested calls can be deferred or
    # skipped. Calls surrounding the sink can still run after it.
    interval = nodes.grep(Prism::CallNode).select do |x|
      x.location.start_offset >= origin.location.end_offset && x.location.end_offset <= n.location.end_offset &&
        !x.equal?(n)
    end
    data.merge(factory:args.first.unescaped,strategy:origin.name,
      traits:args.drop(1).grep(Prism::SymbolNode).map(&:unescaped),
      complex:args.drop(1).any? { !(Prism::SymbolNode === _1 || Prism::KeywordHashNode === _1) },
      interval:interval.sort_by { _1.location.start_offset }.map { |x| [x.name,span(x)] },
      obligations:%w[factory_result lexical_origin effective_lookup stable_until_send effects_closed])
  end

  def scan(root,names)
    files = Dir.chdir(root) { Dir.glob("{app,spec,lib,config}/**/*.rb").sort }
    raise if files.empty?
    hashes = {}
    calls,defs,gaps,refs = [],[],[],[]
    files.each do |path|
      src = File.binread(File.join(root,path))
      digest = hashes[path] = Digest::SHA256.hexdigest(src)
      nodes,p = index(src)
      unless nodes
        gaps << path
        next
      end
      nodes.each do |n|
        if Prism::SymbolNode === n || Prism::StringNode === n
          refs << [path,n.unescaped,span(n)] if names.key?(n.unescaped)
        end
        next unless n.respond_to?(:name) && names.key?(n.name.to_s)
        if Prism::CallNode === n
          calls << site(n,nodes,p).merge(path:,sha:digest)
        elsif Prism::DefNode === n && !n.receiver
          klass = scopes(n,p).find { Prism::ClassNode === _1 }
          defs << {path:,sha:digest,selector:n.name,owner:klass&.constant_path&.slice,position:span(n),
            body:Digest::SHA256.hexdigest(n.slice)}
        end
      end
    end
    {manifest:Digest::SHA256.hexdigest(JSON.generate(hashes)),files:files.size,gaps:,defs:,calls:,refs:,accepted:false}
  end
end

if $PROGRAM_NAME == __FILE__
  report = Sites.scan(ARGV.fetch(0),JSON.parse(File.read(ARGV.fetch(1))))
  warn [report[:files],report[:gaps].size,report[:defs].size,report[:calls].size,
        report[:calls].select { _1[:factory] }.map { _1[:selector] }.tally].inspect
  puts JSON.pretty_generate(report)
end
