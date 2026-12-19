# frozen_string_literal: true
require_relative "normal_inputs"

# Compile straight-line argument transformations with an optional
# short-circuit identity exit. All member facts are conditional.
module ReceiverTransform
  module_function

  def chain(node,param)
    calls = []
    while Prism::CallNode === node
      return if node.block || node.safe_navigation? || !node.receiver
      args = node.arguments&.arguments || []
      return unless args.all? do |arg|
        !arg.breadth_first_search do |n|
          !%i[constant_path_node constant_read_node regular_expression_node string_node
              keyword_hash_node assoc_node symbol_node].include?(n.type)
        end
      end
      calls.unshift(node)
      node = node.receiver
    end
    calls if Prism::LocalVariableReadNode === node && node.name == param && node.depth.zero?
  end

  def describe(fn)
    return unless Prism::StatementsNode === fn.body
    params = fn.parameters
    return unless params && params.requireds.one? && params.compact_child_nodes == params.requireds
    return unless Prism::RequiredParameterNode === params.requireds.first
    param = params.requireds.first.name
    stmts = fn.body.body
    return unless (1..2).cover?(stmts.size)
    checks = []
    if stmts.size == 2
      guard = stmts.first
      return unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.one?
      ret = guard.statements.body.first
      return unless Prism::ReturnNode === ret && ret.arguments&.arguments&.one?
      return unless chain(ret.arguments.arguments.first,param) == []
      pred = guard.predicate
      terms = Prism::AndNode === pred ? [pred.left,pred.right] : [pred]
      checks = terms.map do |term|
        calls = chain(term,param)
        return unless calls&.any?
        calls
      end
    end
    tail = chain(stmts.last,param) or return
    {digest:Digest::SHA256.hexdigest(fn.slice),checks:,tail:}
  end

  def walk(calls,type,api,deps)
    calls.each do |node|
      key = [type,node.name,node.arguments&.arguments&.size || 0]
      contract = api[key] or return
      deps << [key,node.location.start_offset,contract.fetch(:dependency)]
      return :raises if contract[:raises_only]
      type = contract.fetch(:output)
    end
    type
  end

  def specialize(fn,types,api)
    shape = describe(fn) or return {}
    types.to_h do |type|
      deps = [shape[:digest]]
      first, *rest = shape[:checks]
      checked = first && walk(first,type,api,deps)
      return {} if first && !checked
      if checked == :raises
        rule = {raises_only:true,outputs:[]}
      else
        return {} unless rest.all? { |calls| String === walk(calls,type,api,deps) }
        result = walk(shape[:tail],type,api,deps) or return {}
        outputs = first ? [type] : []
        outputs << result unless result == :raises
        rule = {outputs:outputs.uniq,raises_only:outputs.empty?}
      end
      [type,rule.merge(complete:true,dependencies:deps)]
    end
  end
end
