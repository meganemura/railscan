# frozen_string_literal: true
require "rbs"
require_relative "uniform_exit"

# Relational postcondition on normal completion. It neither admits new
# calls nor bounds storage without an independent complete write inventory.
module BranchWriter
  module_function

  # All writes to the field are dominated by a successful core class test.
  # The argument may come from any caller, including an unknown external one.
  def guard(fn,row,core)
    return unless row[:source] == Digest::SHA256.hexdigest(fn.slice) && core[:boot] == row[:boot] &&
      core[:owner] == "Module" && core[:standard] == true && core[:id]
    branch = fn.body.body.last
    return unless Prism::IfNode === branch && branch.statements&.body&.one?
    pred = branch.predicate
    return unless Prism::CallNode === pred && pred.name == :=== && !pred.safe_navigation? &&
      !pred.block && pred.arguments&.arguments&.one?
    cls = pred.receiver
    return unless Prism::ConstantPathNode === cls && !cls.parent && %w[::String ::Integer ::Symbol].include?(cls.slice)
    return unless core[:type] == cls.slice
    ref = pred.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === ref && ref.name == fn.parameters.requireds.first.name
    offsets = row[:exits].filter_map { _1[:offset] }
    return unless offsets == [branch.statements.body.first.location.start_offset]
    {type:cls.slice,at:pred.location.start_offset,offsets:,core:,source:row[:source],boot:row[:boot]}
  end

  # Join only after checking that all field writes and dispatch contexts
  # in the inventory were accounted for by this body.
  def storage(row,index)
    return unless index.values_at(:boot,:owner,:source,:field) == row.values_at(:boot,:owner,:source,:field)
    return unless index[:writes_complete] == true &&
      index[:writes] == row[:exits].filter_map { _1[:offset] }.sort
    if (guard = index[:guard])
      return unless guard.values_at(:source,:boot) == row.values_at(:source,:boot) && guard[:offsets] == index[:writes]
      return {type:"(#{guard[:type]} | nil)",index:,row:,status: :conditional,
        premise:"every write guarded by stable core class test, initially nil, no other mutations; callers open"}
    end
    return unless index[:calls_complete] == true
    keys = index[:entries]
    return unless Array === keys && keys.any? && keys.uniq == keys && keys.sort == index.fetch(:calls,{}).keys.sort
    types = keys.map do |key|
      hit = index[:calls].fetch(key)
      return unless hit[:proof] && hit[:boot] == row[:boot] && hit[:target] == [row[:owner],row[:name]]
      type = hit[:type]
      return unless String === type && /\A(?:::[A-Z]\w*)+\z/.match?(type)
      type
    end
    {type:"(#{(types.uniq.sort.reject { _1 == "::NilClass" }+['nil']).join(' | ')})",index:,row:,status: :conditional,
     premise:"complete write and entry inventory, initially nil, no other mutations or external dispatch"}
  end

  def derive(fn,owner,boot,sites)
    return unless boot && !fn.receiver && /\A[a-z_]\w*=\z/.match?(fn.name.to_s)
    return unless Prism::StatementsNode === fn.body
    args = fn.parameters&.compact_child_nodes
    return unless args&.one? && Prism::RequiredParameterNode === args.first
    arg = args.first.name
    nodes = [fn.body]
    nodes.each do |n|
      return if n.type.to_s.start_with?("local_variable_") && n.type != :local_variable_read_node && n.name == arg
      return if %i[block_node lambda_node def_node return_node begin_node match_write_node
        for_node while_node until_node break_node next_node retry_node redo_node yield_node].include?(n.type)
      nodes.concat(n.compact_child_nodes)
    end
    source = Digest::SHA256.hexdigest(fn.slice)
    exits = UniformExit.leaves(fn.body).map do |leaf|
      if Prism::InstanceVariableWriteNode === leaf && Prism::LocalVariableReadNode === leaf.value && leaf.value.name == arg
        {result:"Input",field:leaf.name,offset:leaf.location.start_offset}
      elsif Prism::CallNode === leaf && !leaf.safe_navigation? && !leaf.attribute_write?
        site = [owner,source,boot,leaf.location.start_offset,leaf.location.end_offset,leaf.name]
        hit = sites[site] or return
        return unless hit[:complete] == true && hit[:targets]&.any? && hit[:contract] &&
          /\A(?:::[A-Z]\w*)+\z/.match?(hit[:result])
        {result:hit[:result],site:,proof:hit}
      else
        return
      end
    end
    fields = exits.filter_map { _1[:field] }.uniq
    return unless fields.one?
    field = fields.first
    writes = nodes.select { _1.type.to_s.start_with?("instance_variable_") &&
      _1.type != :instance_variable_read_node && _1.name == field }
    return unless writes.map { _1.location.start_offset }.sort == exits.filter_map { _1[:offset] }.sort
    results = exits.map { _1[:result] }.uniq
    signature = "[Input] (Input #{arg}) -> (#{results.join(' | ')})"
    RBS::Parser.parse_method_type(signature)
    {name:fn.name,owner:,source:,boot:,exits:,field:,signature:,status: :conditional,
     premise:"normal return only, complete exit contracts, no reflective local rebinding or argument type change; storage open"}
  end
end
