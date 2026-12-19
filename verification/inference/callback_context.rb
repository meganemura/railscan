# frozen_string_literal: true

module CallbackContext
  module_function
  def first_record(rhs,method,models,positions)
    return unless CountRegion.ordinary?(rhs) && rhs.name == :first && !rhs.arguments
    rel = rhs.receiver
    return unless CountRegion.filter?(rel) && Prism::ConstantReadNode === rel.receiver
    name = rel.receiver.name.to_s
    return unless models.one? { _1["name"] == name } &&
      ArrayReader.reached?(positions,method[:path],rel,"::#{name}.where") &&
      ArrayReader.reached?(positions,method[:path],rhs,"::#{name}::ActiveRecord_Relation#first")
    {model:name,method:method.values_at(:key,:path,:sha),origin:rel.location.start_offset,
      operation: :first,requires:"ordinary Relation#first without limit yields a record or nil"}
  end

  def value(node,row,positions,models,rows,local=nil)
    args = node.arguments&.arguments
    return unless args&.size == 2 && !node.block && !node.safe_navigation?
    field = args.last
    return unless Prism::InstanceVariableReadNode === field
    local ||= rows.select { _1[:key].take(2) == row[:key].take(2) }
    sites = []
    local.each do |method|
      tree = [method[:node]]
      tree.each { tree.concat(_1.compact_child_nodes) }
      return if tree.grep(Prism::CallNode).any? { [:eval,:binding,:instance_variable_set,:remove_instance_variable].include?(_1.name) }
      tree.each do |write|
        next unless write.respond_to?(:name) && write.name == field.name && !(Prism::InstanceVariableReadNode === write)
        return unless Prism::InstanceVariableWriteNode === write
        if ENV["PARENT_CONTEXT"] == "1" && (record = first_record(write.value,method,models,positions))
          sites << record.merge(write:write.location.start_offset)
          next
        end
        return unless Prism::LocalVariableReadNode === write.value
        local_name = write.value.name
        assignments = tree.select { _1.respond_to?(:name) && _1.name == local_name &&
          !(Prism::LocalVariableReadNode === _1) && !(Prism::CallNode === _1) }
        return unless assignments.one? && Prism::LocalVariableWriteNode === assignments.first &&
          assignments.first.depth.zero? && write.value.depth.zero?
        rhs = assignments.first.value
        return unless CountRegion.ordinary?(rhs) && rhs.name == :find_by &&
          Prism::ConstantReadNode === rhs.receiver && rhs.arguments&.arguments&.one? &&
          Prism::KeywordHashNode === rhs.arguments.arguments.first
        name = rhs.receiver.name.to_s
        return unless models.one? { _1["name"] == name } &&
          ArrayReader.reached?(positions,method[:path],rhs,"::#{name}.find_by")
        sites << {model:name,method:method.values_at(:key,:path,:sha),origin:rhs.location.start_offset,write:write.location.start_offset}
      end
    end
    names = sites.map { _1[:model] }.uniq
    return unless names.one?
    {model:names.first,field:field.name,sites:,read:field.location.start_offset,
      requires:"complete lifetime writer set including inherited and mixed-in methods, no generated writer or external injection; skipped callbacks allow nil"}
  end
end
