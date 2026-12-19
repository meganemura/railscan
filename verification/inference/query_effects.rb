# frozen_string_literal: true

module QueryEffects
  module_function

  # Every use of the tracked local in the region must be an understood
  # receiver. Joined effects overapproximate zero or more block executions.
  def uses(nodes,name)
    tree = nodes.dup
    tree.each { tree.concat(_1.compact_child_nodes) }
    parents = {}
    tree.each { |n| n.compact_child_nodes.each { |c| parents[c] = n } }
    accesses = tree.select do |n|
      n.respond_to?(:name) && n.name == name && !(Prism::CallNode === n)
    end
    accesses.map do |n|
      parent = parents[n]
      if Prism::LocalVariableReadNode === n && Prism::CallNode === parent && parent.receiver.equal?(n)
        parent
      else
        n
      end
    end
  end

  def discarded?(tree,op)
    parents = {}
    tree.each { |node| node.compact_child_nodes.each { |child| parents[child] = node } }
    while (parent = parents[op])
      case parent
      when Prism::StatementsNode, Prism::ElseNode
      when Prism::WhenNode, Prism::IfNode, Prism::UnlessNode
        return false unless parent.statements.equal?(op) || Prism::ElseNode === op
      when Prism::CaseNode
        return false unless Prism::WhenNode === op || Prism::ElseNode === op
      when Prism::BlockNode
        caller = parents[parent]
        return false unless Prism::CallNode === caller && caller.name == :each
        op = caller
        next
      else return false
      end
      op = parent
    end
    true
  end

  def merge_operand(arg,models,boot,path,positions)
    return unless Prism::CallNode === arg && !arg.safe_navigation? && !arg.block && Prism::ConstantReadNode === arg.receiver
    name = arg.receiver.name.to_s
    origin = boot["entries"].select { _1["name"] == name }
    return unless origin.one? && origin.first.values_at("defaults","where_owner") == [false,"ActiveRecord::Querying"]
    return unless ArrayReader.reached?(positions,path,arg,"::#{name}.#{arg.name}")
    model = models.select { _1["name"] == name }
    return unless model.one? && arg.arguments&.arguments&.one?
    value = arg.arguments.arguments.first
    case arg.name
    when :group
      return unless Prism::SymbolNode === value && model.first["attributes"].any? { _1["name"] == value.unescaped }
      {grouped:true,origin:origin.first}
    when :where
      return unless Prism::KeywordHashNode === value && value.elements.all? { |e| Prism::AssocNode === e &&
        Prism::SymbolNode === e.key && [Prism::IntegerNode,Prism::StringNode,Prism::TrueNode,Prism::FalseNode].any? { _1 === e.value } }
      {grouped:false,origin:origin.first}
    end
  end

  def transfer(op,name,models,boot,path,positions)
    tree = [op]
    tree.each { tree.concat(_1.compact_child_nodes) }
    return if tree.any? { |n| Prism::ReturnNode === n || Prism::DefNode === n || Prism::LambdaNode === n ||
      Prism::InstanceVariableWriteNode === n || (Prism::CallNode === n && [:eval,:binding,:local_variable_set].include?(n.name)) }
    calls = uses([op],name)
    return if calls.empty?
    effects = calls.map do |call|
      return unless Prism::CallNode === call && call.name == :merge! && !call.block && !call.safe_navigation? &&
        call.arguments&.arguments&.one? && ArrayReader.reached?(positions,path,call,"::ActiveRecord::SpawnMethods#merge!")
      return unless discarded?(tree,call)
      effect = merge_operand(call.arguments.arguments.first,models,boot,path,positions)
      return unless effect
      effect.merge(site:call.location.start_offset,expr:call.slice)
    end
    effects
  end
end
