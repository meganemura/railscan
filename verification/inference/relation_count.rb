# frozen_string_literal: true

require_relative "query_effects"
require_relative "count_scope_graph"
module RelationCount
  module_function

  def load_boot(root)
    return unless ENV["COUNT_BOOT"]
    path = ENV.fetch("COUNT_BOOT")
    boot = JSON.parse(File.read(path))
    raise "different boot" unless boot["facts"] == Digest::SHA256.file("#{root}/.sigfactory/facts.json").hexdigest
    boot["scopes"] = CountScopeGraph.index(root) if ENV["COUNT_SCOPES"] == "1"
    boot.merge("digest"=>Digest::SHA256.file(path).hexdigest)
  end

  def track(row,positions,models,boot)
    b = row[:node].body
    return unless boot && Prism::StatementsNode === b
    seed,*rest = b.body
    return unless Prism::LocalVariableWriteNode === seed
    root = seed.value
    return unless Prism::CallNode === root && !root.block && !root.safe_navigation? && Prism::ConstantReadNode === root.receiver
    scope = nil
    if root.name == :where
      return unless root.arguments&.arguments&.one? && Prism::KeywordHashNode === root.arguments.arguments.first
      return unless root.arguments.arguments.first.elements.all? do |entry|
        Prism::AssocNode === entry && Prism::SymbolNode === entry.key &&
          [Prism::StringNode,Prism::SymbolNode,Prism::IntegerNode,Prism::TrueNode,Prism::FalseNode].any? { _1 === entry.value }
      end
    elsif boot["scopes"]
      args = root.arguments&.arguments || []
      return unless args.empty? || (args.one? && Prism::InstanceVariableReadNode === args.first)
      scope = CountScopeGraph.resolve(root.receiver.name.to_s,root.name,models,boot,arity:args.size)
      return unless scope
    else
      return
    end
    name = root.receiver.name.to_s
    model = models.select { _1["name"] == name }
    return unless model.one? && ArrayReader.reached?(positions,row[:path],root,"::#{name}.#{root.name}")
    origins = boot.fetch("entries").select { _1["name"] == name }
    return unless origins.one? && origins.first.values_at("defaults","where_owner","count_owner") ==
      [false,"ActiveRecord::Querying","ActiveRecord::Calculations"]
    states = [scope ? scope[:state] : :plain]
    history = [[root.location.start_offset,states]]
    until rest.empty? || Prism::InstanceVariableWriteNode === rest.first
      op = rest.shift
      if ENV["QUERY_EFFECTS"] == "1" && (effects = QueryEffects.transfer(op,seed.name,models,boot,row[:path],positions))
        states = states | [:grouped] if effects.any? { _1[:grouped] }
        history << [op.location.start_offset,effects,states]
        next
      end
      conditional = Prism::IfNode === op
      if conditional
        return unless !op.subsequent && op.statements&.body&.one? && Prism::InstanceVariableReadNode === op.predicate
        op = op.statements.body.first
      end
      return unless Prism::LocalVariableWriteNode === op && op.name == seed.name
      call = op.value
      return unless Prism::CallNode === call && !call.block && !call.safe_navigation? &&
        Prism::LocalVariableReadNode === call.receiver && call.receiver.name == seed.name && call.arguments&.arguments&.one?
      arg = call.arguments.arguments.first
      case call.name
      when :group
        return unless Prism::SymbolNode === arg && model.first["attributes"].any? { _1["name"] == arg.unescaped } &&
          ArrayReader.reached?(positions,row[:path],call,"::#{name}::ActiveRecord_Relation#group")
        states = conditional ? (states | [:grouped]) : [:grouped]
      when :limit, :offset
        return unless Prism::IntegerNode === arg && ArrayReader.reached?(positions,row[:path],call,"::ActiveRecord::QueryMethods##{call.name}")
      else return
      end
      history << [op.location.start_offset,call.slice,states]
    end
    write = rest.shift
    return unless Prism::InstanceVariableWriteNode === write
    count = write.value
    return unless Prism::CallNode === count && count.name == :count && !count.arguments && !count.block && !count.safe_navigation?
    copy = count.receiver
    return unless Prism::CallNode === copy && copy.name == :dup && !copy.arguments && !copy.block && !copy.safe_navigation? &&
      Prism::LocalVariableReadNode === copy.receiver && copy.receiver.name == seed.name
    covered = [write]
    if states.include?(:grouped)
      correction = NormalizedCount.normalization(rest.shift,write.name)
      return unless correction
      covered << correction
    end
    return unless rest.one? && NormalizedCount.field?(rest.first,write.name)
    {covered:,proof:{scope:,history:,root:origins.first,boot:boot["digest"],site:row.values_at(:key,:site,:path,:sha),
      requires:"standard relation operations and count, no ambient scope or reentrant writes; normal exit"}}
  end
end
