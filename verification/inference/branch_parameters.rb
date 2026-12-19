# frozen_string_literal: true
require_relative "parameter_projection"

module BranchParameters
  module_function

  def branches(node)
    if Prism::IfNode === node
      return unless node.statements&.body&.one? && node.subsequent
      rest = branches(node.subsequent)
      rest && [node.statements.body.first,*rest]
    elsif Prism::ElseNode === node && node.statements&.body&.one?
      [node.statements.body.first]
    end
  end

  def derive(fn,owner,tree,spaces)
    return unless Prism::StatementsNode === fn.body && CallShape.shape(fn)
    leaves = branches(fn.body.body.last)
    return unless leaves
    return if fn.body.breadth_first_search { |n| %i[return_node block_node lambda_node def_node yield_node begin_node].include?(n.type) }
    container = tree.select do |n|
      (Prism::ModuleNode === n || Prism::ClassNode === n) &&
        n.location.start_offset < fn.location.start_offset && n.location.end_offset > fn.location.end_offset
    end.min_by { _1.slice.bytesize }
    return unless container && container.constant_path.slice == owner.delete_suffix("::ClassMethods")
    scope = container.constant_path.slice
    return unless spaces[scope]&.one?
    values = []
    origins = []
    param = fn.parameters&.requireds&.first
    leaves.each do |leaf|
      if Prism::ConstantReadNode === leaf
        writes = container.body.body.select { Prism::ConstantWriteNode === _1 && _1.name == leaf.name }
        return unless writes.one? && Prism::StringNode === writes.first.value &&
          spaces[scope].first["constants"].include?(leaf.name.to_s)
        origins << [scope,leaf.name,writes.first.location.start_offset,writes.first.slice]
        values << "::String"
      elsif Prism::LocalVariableReadNode === leaf && param && leaf.name == param.name && leaf.depth.zero?
        return if fn.body.breadth_first_search { |n| n.respond_to?(:name) && n.name == param.name && !(Prism::LocalVariableReadNode === n) }
        values << "Input"
      elsif Prism::CallNode === leaf && !leaf.receiver && leaf.name == :raise && !leaf.block
        origins << [:raise,leaf.location.start_offset]
      else
        return
      end
    end
    return if values.empty? || origins.empty?
    {types:values.uniq,origins:,parameter:values.include?("Input") ? param.name : nil,
      assumes:"stable lexical constants from literal definitions, Kernel raise, standard locals without reflective mutation, normal returns"}
  end
end
