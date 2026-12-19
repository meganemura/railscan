# frozen_string_literal: true
module ContextInput
  module_function

  # Reuse the exact constructor and first argument inventory. Every caller
  # must provide the same model or explicit nil in the second slot.
  def value(node,row,positions,models)
    args = node.arguments&.arguments
    return unless args&.size == 2 && !node.block && !node.safe_navigation?
    arg = args.last
    return {literal_nil:true} if Prism::NilNode === arg
    return unless Prism::InstanceVariableReadNode === arg
    body = row[:node].body
    return unless Prism::StatementsNode === body
    i = body.body.index(node)
    return unless i && i > 0
    write = body.body[i-1]
    return unless Prism::InstanceVariableWriteNode === write && write.name == arg.name
    rhs = write.value
    return unless CountRegion.ordinary?(rhs) && rhs.name == :find_by &&
      Prism::ConstantReadNode === rhs.receiver && rhs.arguments&.arguments&.one? &&
      Prism::KeywordHashNode === rhs.arguments.arguments.first
    name = rhs.receiver.name.to_s
    return unless models.one? { _1["name"] == name } &&
      ArrayReader.reached?(positions,row[:path],rhs,"::#{name}.find_by")
    {model:name,field:arg.name,origin:rhs.location.start_offset,read:arg.location.start_offset}
  end

  def solve(row,shapes,local,storage,ns,updates,evidence)
    owner = row[:key].first
    params = row[:node].parameters
    return unless params && params.requireds.size == 2 && params.compact_child_nodes == params.requireds &&
      params.requireds.all? { Prism::RequiredParameterNode === _1 } && row[:types][1] == "untyped"
    inputs = shapes.map { _1[:context] }
    return unless inputs.all? && inputs.any? { _1[:literal_nil] }
    names = inputs.filter_map { _1[:model] }.uniq
    return unless names.one?
    type = "(::#{names.first})?"
    updates[[owner,:constructor,1]] = type
    proof = {owner:,inputs:,type:,source:row.values_at(:path,:sha,:site),
      requires:"complete constructor closure; ordinary find_by; no intervening helper mutation or hidden writers"}
    evidence << proof
    body = row[:node].body
    return unless Prism::StatementsNode === body
    param = params.requireds.last.name
    nodes = [body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.any? { _1.respond_to?(:name) && _1.name == param && !(Prism::LocalVariableReadNode === _1) }
    tree = local.map { _1[:node] }
    tree.each { tree.concat(_1.compact_child_nodes) }
    return if tree.grep(Prism::CallNode).any? { [:binding,:eval,:instance_variable_set,:remove_instance_variable].include?(_1.name) }
    body.body.grep(Prism::InstanceVariableWriteNode).each do |write|
      next unless Prism::LocalVariableReadNode === write.value && write.value.name == param
      field = write.name
      next unless storage[[owner,:instance,field]].empty?
      next if ns["defined_methods"].any? { _1["name"] == "#{field.to_s.delete_prefix('@')}=" }
      next unless tree.select { _1.respond_to?(:name) && _1.name == field && !(Prism::InstanceVariableReadNode === _1) } == [write]
      updates[[owner,:ivar,field]] = type
      proof[:store] = [field,write.location.start_offset]
    end
  end
end
