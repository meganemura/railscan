# frozen_string_literal: true
require_relative "relation_family"
require_relative "intersection"

# Forget the grouping dimension only when both outcomes normalize immediately.
# This is a conditional write summary, never a stable storage type.
module TotalCount
  module_function
  def classify(row,field,models,positions,boot)
    return unless boot && boot["scopes"]
    list = row[:node].body.body
    seed = list.first
    return unless Prism::LocalVariableWriteNode === seed
    init = seed.value
    reached = ->(op,decl) { ArrayReader.reached?(positions,row[:path],op,decl) }
    if ENV["COUNT_FAMILY"] == "1" && (info = RelationFamily.seed(init,models,boot,reached))
      name,source,family = info
    else
      return unless CountRegion.ordinary?(init) && Prism::ConstantReadNode === init.receiver &&
        init.arguments&.arguments&.one?
      name = init.receiver.name.to_s
      source = CountScopeGraph.resolve(name,init.name,models,boot,arity:1)
      return unless reached.call(init,"::#{name}.#{init.name}")
    end
    origin = boot["entries"].select { _1["name"] == name }
    return unless source && origin.one? && origin.first["count_owner"] == "ActiveRecord::Calculations"
    i = list.index { Prism::InstanceVariableWriteNode === _1 && _1.name == field }
    return unless i && i > 1
    write = list[i]
    correction = NormalizedCount.normalization(list[i+1],field)
    return unless correction
    count = write.value
    return unless CountRegion.ordinary?(count) && count.name == :count && !count.arguments
    copy = count.receiver
    return unless CountRegion.ordinary?(copy) && copy.name == :dup && !copy.arguments &&
      Prism::LocalVariableReadNode === copy.receiver && copy.receiver.name == seed.name
    prefix = list[1...i]
    tree = prefix.dup
    tree.each { tree.concat(_1.compact_child_nodes) }
    return if tree.grep(Prism::CallNode).any? { [:eval,:binding,:local_variable_set].include?(_1.name) }
    uses = QueryEffects.uses(prefix,seed.name)
    writes = uses.grep(Prism::LocalVariableWriteNode)
    return unless writes.all? { QueryEffects.discarded?(tree,_1) }
    edges = (uses - writes).map do |op|
      return unless CountRegion.ordinary?(op) && op.arguments
      if writes.any? { _1.value.equal?(op) }
        return unless reached.call(op,"::#{name}::ActiveRecord_Relation##{op.name}")
        unless [:group,:joins,:where].include?(op.name)
          return unless family && op.arguments.arguments.one?
          path = RelationFamily.scope(boot["scopes"],family,op.name,1)
          return unless path
          source << path
        end
      else
        return unless [:joins!,:where!].include?(op.name) && reached.call(op,"::ActiveRecord::QueryMethods##{op.name}")
        tail = tree.find { Prism::CallNode === _1 && _1.receiver.equal?(op) }
        if tail && !(CountRegion.ordinary?(tail) && tail.name == :where! && tail.arguments)
          return unless ENV["COUNT_INTERSECTION"] == "1" && op.name == :joins!
          intersection = Intersection.proof(tail,models,boot,reached)
          return unless intersection
        end
        return unless QueryEffects.discarded?(tree,tail || op)
      end
      [op.location.start_offset,op.name,tail&.name,intersection].compact
    end
    return unless writes.all? { uses.include?(_1.value) }
    [[write,correction],{site:row.values_at(:path,:site,:sha),source:,origin:origin.first,edges:,
      offsets:[write,correction].map { _1.location.start_offset },boot:boot["digest"],
      requires:"ordinary AR relation operations preserving receiver class; Kernel dup, Calculations count Integer|Hash, standard Hash and no observable interruption"}]
  end
end
