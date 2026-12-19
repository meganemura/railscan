# frozen_string_literal: true
module CountRegion
  module_function

  def ordinary?(n)
    Prism::CallNode === n && !n.safe_navigation? && !n.block
  end

  def filter?(n)
    ordinary?(n) && n.name == :where && n.arguments&.arguments&.one? &&
      Prism::KeywordHashNode === n.arguments.arguments.first
  end

  # Extract dependencies; this alone does not establish any API contract.
  def shape(call,scopes)
    return unless ordinary?(call) && call.arguments&.arguments&.one?
    arg = call.arguments.arguments.first
    if call.name == :joins!
      source = ordinary?(arg) && arg.name == :tr ? arg.receiver : arg
      return {kind: :join_sql} if Prism::StringNode === source || Prism::InterpolatedStringNode === source
    end
    return unless call.name == :merge! && ordinary?(arg)
    if filter?(arg) && ordinary?(arg.receiver) && arg.receiver.name == :joins
      join = arg.receiver
      return unless Prism::ConstantReadNode === join.receiver && join.arguments&.arguments&.one? &&
        Prism::SymbolNode === join.arguments.arguments.first
      {kind: :join_filter,model:join.receiver.name.to_s,association:join.arguments.arguments.first.unescaped,root:join}
    elsif arg.name == :or && filter?(arg.receiver) && arg.arguments&.arguments&.one?
      a = arg.receiver
      b = arg.arguments.arguments.first
      return unless filter?(b) && Prism::ConstantReadNode === a.receiver && Prism::ConstantReadNode === b.receiver &&
        a.receiver.name == b.receiver.name
      {kind: :disjunction,model:a.receiver.name.to_s,root:a,other:b}
    elsif Prism::ConstantReadNode === arg.receiver && arg.arguments&.arguments&.one?
      name = arg.receiver.name.to_s
      defs = scopes.fetch([name,arg.name.to_s],[])
      return unless defs.one?
      body,site,param = defs.first
      return unless param && ordinary?(body) && body.name == :where && body.arguments&.arguments&.size == 2
      sql,ref = body.arguments.arguments
      return unless Prism::StringNode === sql && Prism::LocalVariableReadNode === ref && ref.name == param
      base = body.receiver
      return unless ordinary?(base) && !base.receiver && base.name == :joins && base.arguments&.arguments&.one? &&
        Prism::StringNode === base.arguments.arguments.first
      {kind: :scope_filter,model:name,site:,root:arg}
    end
  end
end

module CountRegion
  module_function
  def classify(row,field,models,positions,boot)
    b = row[:node].body
    return unless boot && boot["scopes"] && Prism::StatementsNode === b
    seed = b.body.first
    return unless Prism::LocalVariableWriteNode === seed
    init = seed.value
    return unless ordinary?(init) && Prism::ConstantReadNode === init.receiver && init.arguments&.arguments&.one? &&
      Prism::InstanceVariableReadNode === init.arguments.arguments.first
    name = init.receiver.name.to_s
    scope = CountScopeGraph.resolve(name,init.name,models,boot,arity:1)
    return unless scope && scope[:state] == :plain && ArrayReader.reached?(positions,row[:path],init,"::#{name}.#{init.name}")
    i = b.body.index { |n| Prism::InstanceVariableWriteNode === n && n.name == field }
    return unless i && i > 1
    write = b.body[i]
    count = write.value
    return unless ordinary?(count) && count.name == :count && !count.arguments
    copy = count.receiver
    return unless ordinary?(copy) && copy.name == :dup && !copy.arguments &&
      Prism::LocalVariableReadNode === copy.receiver && copy.receiver.name == seed.name
    reached = ->(op,decl) { ArrayReader.reached?(positions,row[:path],op,decl) }
    return unless reached.call(count,"::#{name}::ActiveRecord_Relation#count") && reached.call(copy,"::Kernel#dup")
    region = b.body[1...i]
    tree = region.dup
    tree.each { tree.concat(_1.compact_child_nodes) }
    return if tree.grep(Prism::CallNode).any? { [:eval,:binding,:local_variable_set].include?(_1.name) }
    calls = QueryEffects.uses(region,seed.name)
    return if calls.empty?
    effects = calls.map do |op|
      return unless QueryEffects.discarded?(tree,op)
      effect = shape(op,boot["scopes"])
      return unless effect
      if effect[:kind] == :join_sql
        return unless reached.call(op,"::ActiveRecord::QueryMethods#joins!")
      else
        return unless reached.call(op,"::ActiveRecord::SpawnMethods#merge!")
        target = effect[:model]
        model = models.select { _1["name"] == target }
        return unless model.one?
        origins = boot["entries"].select { _1["name"] == target }
        return unless origins.one? && origins.first["defaults"] == false
        root = effect[:root]
        return unless reached.call(root,"::#{target}.#{root.name}")
        case effect[:kind]
        when :join_filter
          return unless model.first["associations"].one? { _1["name"] == effect[:association] && !_1["held"] }
          return unless reached.call(op.arguments.arguments.first,"::#{target}::ActiveRecord_Relation#where")
        when :scope_filter
          return unless model.first["scopes"].include?(root.name.to_s)
        when :disjunction
          return unless reached.call(effect[:other],"::#{target}.where") &&
            reached.call(op.arguments.arguments.first,"::#{target}::ActiveRecord_Relation#or")
        end
        effect[:origin] = origins.first
      end
      effect.except(:root,:other).merge(offset:op.location.start_offset)
    end
    # Early returns do not pass through this write. Do not infer the
    # method return or assume it reaches its last statement.
    [write,{scope:,effects:,site:row.values_at(:path,:site,:sha),boot:boot["digest"],
      requires:"ordinary query methods, no ambient grouping or hidden mutation; only paths reaching this write"}]
  end
end
