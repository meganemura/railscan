# frozen_string_literal: true

# Conditional preimage of the normal single-record create!/update! contract.
# Interpret only direct local transfers and known collection associations.
class WriteDomains
  attr_reader :edges

  def initialize(root,flow)
    @edges = []
    @inputs = flow.hypotheses
    @models = JSON.parse(File.read("#{root}/.sigfactory/facts.json")).fetch("models").to_h { [_1["name"],_1] }
    @fields = {}
    flow.edges.each do |row|
      next unless row[:line] && row[:param][1] == "initialize"
      owner,method,arg = row[:param]
      type = @inputs.fetch([owner,method],{})[arg]
      @fields[[owner,row[:target]]] = type.split(" | ").map { _1.delete_prefix("::") } if type
    end
    flow.sources.each_key { |path| walk(Prism.parse_file(File.join(root,path)).value,"",path) }
  end

  def walk(node,owner,path)
    if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
      owner = [owner,node.constant_path.slice].reject(&:empty?).join("::")
    end
    if node.is_a?(Prism::DefNode)
      return if node.receiver || !node.body.is_a?(Prism::StatementsNode)
      args = (node.parameters&.requireds || []).grep(Prism::RequiredParameterNode).map(&:name)
      locals = {}
      node.body.body.each do |stmt|
        expr = stmt.is_a?(Prism::LocalVariableWriteNode) ? stmt.value : stmt
        names = target(expr,owner,locals)
        if expr.is_a?(Prism::CallNode) && [:create!,:update!].include?(expr.name) && !names.empty?
          add(expr,names,args,path,owner,node.name)
        end
        if stmt.is_a?(Prism::LocalVariableWriteNode)
          locals[stmt.name] = names
          args.delete(stmt.name)
        end
      end
      return
    end
    node.compact_child_nodes.each { walk(_1,owner,path) }
  end

  def target(n,owner,locals)
    case n
    when Prism::InstanceVariableReadNode then @fields.fetch([owner,n.name],[])
    when Prism::LocalVariableReadNode then locals.fetch(n.name,[])
    when Prism::ConstantReadNode then @models.key?(n.slice) ? [n.slice] : []
    when Prism::CallNode
      return [] if n.safe_navigation? || n.block
      parents = target(n.receiver,owner,locals)
      return parents if [:create!,:update!].include?(n.name)
      return [] if n.arguments
      parents.map do |parent|
        link = @models.fetch(parent)["associations"].find { _1["name"] == n.name.to_s }
        return [] unless link && @models.key?(link["model"])
        link["model"]
      end.uniq
    else []
    end
  end

  def add(expr,names,args,path,owner,method)
    list = expr.arguments&.arguments
    return unless list&.one? && list.first.is_a?(Prism::KeywordHashNode)
    pairs = list.first.elements
    return unless pairs.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
    pairs.each do |pair|
      next unless pair.value.is_a?(Prism::LocalVariableReadNode) && args.include?(pair.value.name)
      field = pair.key.unescaped
      domains = names.map do |name|
        attr = @models.fetch(name)["attributes"].find { _1["name"] == field }
        attr && !attr["null"] && attr["writes"]
      end
      next unless domains.all? && domains.uniq.one? && !domains.first.include?("untyped")
      edges << {param: [owner,method.to_s,pair.value.name.to_s],path:,line: expr.location.start_line,
                receiver: expr.receiver.slice, call: expr.name, models: names, field:, type: domains.first}
    end
  end

  def hypotheses
    result = @inputs.transform_values(&:dup)
    edges.group_by { _1[:param] }.each do |(owner,name,arg),rows|
      inputs = result[[owner,name]] ||= {}
      values = (rows.map { _1[:type] } + [inputs[arg]]).compact.uniq
      values.one? ? inputs[arg] = values.first : inputs.delete(arg)
    end
    result
  end
end
