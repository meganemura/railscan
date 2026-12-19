# frozen_string_literal: true
require "json"
require "prism"
require "digest"
require "rbs"

# Expression-only certificates. Never install the unrestricted aggregate
# overloads into a workspace containing grouped or external relations.
class RelationStates
  def initialize(app,report,attrs)
    @app = app
    @models = JSON.parse(File.read("#{app}/.sigfactory/facts.json"))["models"].to_h { [_1["name"],_1] }
    @attrs = JSON.parse(File.read(attrs))
    @calls = {}
    report["calls"].zip(report["expressions"]).each do |(key,kind,decl),value|
      file,a,b,name = key
      site = [file,a["line"],a["column"],b["line"],b["column"],name]
      @calls[site] = @calls.key?(site) ? nil : [kind,decl,value[1]]
    end
    @scopes = Hash.new { |h,k| h[k] = [] }
    @files = {}
    Dir.glob("{app,test}/**/*.rb",base:app).each do |path|
      ast = Prism.parse_file("#{app}/#{path}")
      raise path unless ast.success?
      nodes = [ast.value]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      @files[path] = nodes
      nodes.grep(Prism::CallNode).each do |n|
        next unless n.name == :scope
        arg,fn = n.arguments&.arguments
        next unless Prism::SymbolNode === arg
        @scopes[arg.unescaped] << [path,fn]
      end
    end
  end

  def key(node)
    l = node.location
    [@path,l.start_line,l.start_character_column,l.end_line,l.end_character_column,node.name.to_s]
  end

  def relation(node,trace)
    return unless node
    trace << [node.location.start_line,node.slice]
    case node
    when Prism::ConstantReadNode,Prism::ConstantPathNode
      model = node.slice.delete_prefix("::")
      return [model,nil] if @models.key?(model)
    when Prism::LocalVariableReadNode
      return unless node.depth.zero?
      defs = @nodes.grep(Prism::DefNode).select { _1.location.start_offset < node.location.start_offset && _1.location.end_offset >= node.location.end_offset }
      return unless defs.one? && Prism::StatementsNode === defs.first.body
      writes = defs.first.body.body.select { Prism::LocalVariableWriteNode === _1 && _1.name == node.name }
      return unless writes.one? && writes.first.location.end_offset < node.location.start_offset
      refs = @nodes.select do |n|
        n.location.start_offset.between?(writes.first.location.end_offset,node.location.start_offset-1) &&
          n.class.name.include?("LocalVariable") && n.respond_to?(:name) && n.name == node.name
      end
      return unless refs.empty?
      return relation(writes.first.value,trace)
    when Prism::CallNode
      return if node.safe_navigation? || node.block
      _,decl,type = @calls[key(node)]
      trace << [decl,type]
      case node.name
      when :group,:regroup
        prior = relation(node.receiver,trace)
        args = node.arguments&.arguments
        return unless prior && (node.name == :regroup || !prior.last) && args&.one? && Prism::SymbolNode === args.first
        return [prior.first,args.first.unescaped]
      when :where,:order,:limit
        return relation(node.receiver,trace) if node.receiver
        model = decl&.first.to_s[/\A::([\w:]+)::ActiveRecord_Associations_CollectionProxy#/,1]
        return [model,nil] if model && @models.key?(model)
      else
        return unless decl&.one?
        model = type.to_s[/::([\w:]+)::ActiveRecord_(?:Relation|Associations_CollectionProxy)\b/,1]
        return unless @models.key?(model)
        host = decl.first.split("#").first.delete_prefix("::")
        assoc = @models.dig(host,"associations")&.find { _1["name"] == node.name.to_s && _1["model"] == model && _1["collection"] }
        if assoc
          trace << assoc
          return [model,nil]
        end
        return unless @models[model]["scopes"]&.include?(node.name.to_s) && decl.first == "::#{model}.#{node.name}"
        return unless !node.receiver || Prism::ConstantReadNode === node.receiver
        scopes = @scopes[node.name.to_s]
        return unless scopes.one?
        path,fn = scopes.first
        return unless Prism::LambdaNode === fn && fn.body.body.one?
        query = fn.body.body.first
        return unless Prism::CallNode === query && !query.block
        trace << [path,fn.slice,Digest::SHA256.file("#{@app}/#{path}").hexdigest]
        query = query.receiver if query.name == :not
        return [model,nil] if Prism::CallNode === query && query.name == :where && !query.receiver
      end
    end
    nil
  end

  def aggregate(node,model,group,trace)
    state = !model ? :unknown : group ? :grouped : :plain
    type = nil
    args = node.arguments&.arguments || []
    if model && node.name == :count && (args.empty? || args.one? && Prism::SymbolNode === args.first)
      type = "::Integer"
    elsif model && node.name != :count && args.one? && Prism::SymbolNode === args.first
      fact = @attrs.find { _1["model"] == model && _1["column"] == args.first.unescaped && _1["tag"] == "integer" }
      if fact && Digest::SHA256.file("#{@app}/#{fact['path']}").hexdigest == fact["sha"]
        trace << fact
        type = "::#{fact['reads']}#{'?' unless node.name == :sum}"
      end
    end
    # Null association scopes short-circuit calculation before SQL casts.
    if type && node.name == :sum && !group && trace.any? { |entry| entry.is_a?(Hash) && entry["collection"] || entry.to_s.include?("ActiveRecord_Associations_CollectionProxy") }
      type = "(#{type} | 0)"
      trace << "null association scope can bypass deserialize"
    end
    if group && type
      col = @models[model]["attributes"].find { _1["name"] == group }
      trace << col
      type = col && !col["null"] && col["type"] == "ActiveRecord::Enum::EnumType" ? "::Hash[(#{col.fetch('reads')}), #{type}]" : nil
    end
    RBS::Parser.parse_type(type) if type
    [state,type]
  end

  def evaluate
    @files.flat_map do |path,nodes|
      @path,@nodes = path,nodes
      nodes.grep(Prism::CallNode).filter_map do |node|
        next unless [:sum,:maximum,:minimum,:count].include?(node.name) && !node.block
        next unless @calls.key?(key(node))
        _,decl, = @calls[key(node)]
        next if decl&.any? { _1.start_with?("::Array#") }
        trace = []
        model,group = relation(node.receiver,trace)
        state,type = aggregate(node,model,group,trace)
        {site:key(node),sha:Digest::SHA256.file("#{@app}/#{path}").hexdigest,state:,model:,group:,type:,trace:}
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  app,input,attrs,out = ARGV
  base = JSON.parse(File.read(input)).first
  rows = RelationStates.new(app,base,attrs).evaluate
  info = {verified:false,rows:,requires:["standard SQL aggregates and deserialization, enum values valid",
    "no injected scopes or alias mutations, stock association readers without grouping, unchanged source and schema",
    "only normal completion, all other receiver origins are open"],diagnostics:base["entries"]}
  File.open(out,"wx") { _1.write(JSON.pretty_generate(info)) }
  p rows.map { [_1[:state],_1[:type]] }.tally
end
