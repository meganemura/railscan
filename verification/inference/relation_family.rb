# frozen_string_literal: true

# Model-preserving scope expressions. No claim about group or row count.
module RelationFamily
  module_function
  API = %i[all includes joins where preload group].freeze
  def scope(index,model,key,arity,stack=[])
    pair = [model["name"],key.to_s]
    return if stack.include?(pair) || !model["scopes"].include?(key.to_s)
    defs = index.fetch(pair,[])
    return unless defs.one?
    expr,site,param = defs.first
    return unless arity == (param ? 1 : 0)
    walk = lambda do |n|
      if Prism::IfNode === n
        alt = n.subsequent
        next unless Prism::ElseNode === alt && n.statements&.body&.one? && alt.statements&.body&.one?
        pred = [n.predicate]
        pred.each { pred.concat(_1.compact_child_nodes) }
        next unless pred.all? { |t| [Prism::ParenthesesNode,Prism::StatementsNode,Prism::AndNode,
          Prism::LocalVariableReadNode].include?(t.class) || (CountRegion.ordinary?(t) && !t.arguments) }
        branches = [n.statements,alt.statements].map { walk.call(_1.body.first) }
        next branches if branches.all?
        next
      end
      next unless CountRegion.ordinary?(n)
      prev = n.receiver ? walk.call(n.receiver) : :current
      next unless prev
      if API.include?(n.name)
        args = n.arguments&.arguments || []
        next if n.name == :all ? !args.empty? : args.empty?
        next unless args.all? { |arg| [Prism::KeywordHashNode,Prism::StringNode,Prism::SymbolNode,Prism::LocalVariableReadNode].include?(arg.class) }
        [prev,n.name]
      elsif !n.arguments
        dep = scope(index,model,n.name,0,stack+[pair])
        [prev,dep] if dep
      end
    end
    path = walk.call(expr)
    {pair:,site:,path:} if path
  end

  def seed(init,models,boot,reached)
    return unless CountRegion.ordinary?(init) && !init.arguments
    root = init.receiver
    return unless CountRegion.ordinary?(root) && Prism::ConstantReadNode === root.receiver && root.arguments&.arguments&.one?
    name = root.receiver.name.to_s
    matches = models.select { _1["name"] == name }
    return unless matches.one? && reached.call(root,"::#{name}.#{root.name}") &&
      reached.call(init,"::#{name}::ActiveRecord_Relation##{init.name}")
    paths = [scope(boot["scopes"],matches.first,root.name,1),scope(boot["scopes"],matches.first,init.name,0)]
    [name,paths,matches.first] if paths.all?
  end
end
