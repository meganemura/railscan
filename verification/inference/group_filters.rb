# frozen_string_literal: true

module GroupFilters
  module_function

  # A where chain does not add a grouping key. Do not cross a user scope,
  # merge, group, custom select, block exit or unknown query operation.
  def origin(group,path,positions)
    cursor = group.receiver
    chain = []
    while CountRegion.ordinary?(cursor)
      step = cursor
      return unless step.arguments&.arguments&.any?
      return if step.breadth_first_search { |n| [:return_node,:break_node,:begin_node,:lambda_node,:block_node,:next_node].include?(n.type) }
      case step.name
      when :not
        link = step.receiver
        return unless CountRegion.ordinary?(link) && link.name == :where && !link.arguments
        cursor = link.receiver
      when :where
        cursor = step.receiver
      else
        return
      end
      chain << step
    end
    return unless Prism::ConstantReadNode === cursor
    model = cursor.name.to_s
    if chain.empty?
      return [model,[]] if ArrayReader.reached?(positions,path,group,"::#{model}.group")
      return
    end
    return unless ENV["GROUP_FILTERS"] == "1"
    return unless chain.last.name == :where
    checks = []
    relation = "::#{model}::ActiveRecord_Relation"
    chain.reverse.each_with_index do |step,i|
      if step.name == :not
        checks << [step.receiver,"#{relation}#where"]
        checks << [step,"::#{model}::_WhereChain#not"]
      else
        checks << [step,i.zero? ? "::#{model}.where" : "#{relation}#where"]
      end
    end
    checks << [group,"#{relation}#group"]
    witnesses = checks.map do |node,decl|
      site = ConstructorBranches.hit(positions,{path:path},node,node.name.to_s,decl)
      return unless site
      site
    end
    [model,witnesses]
  end
end
