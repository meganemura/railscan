# frozen_string_literal: true
require "prism"
require "json"
require "digest"
require "fileutils"

module MemoScope
  module_function

  def memo(fn,writes)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size == 2
    guard,read = fn.body.body
    return unless Prism::UnlessNode === guard && !guard.else_clause && Prism::InstanceVariableReadNode === read
    return unless Prism::DefinedNode === guard.predicate && Prism::InstanceVariableReadNode === guard.predicate.value
    return unless guard.predicate.value.name == read.name && guard.statements&.body&.one?
    w = guard.statements.body.first
    return unless Prism::InstanceVariableWriteNode === w && w.name == read.name && writes[read.name] == [w]
    return if w.value.breadth_first_search { |n| %i[block_node return_node yield_node rescue_node].include?(n.type) }
    [read.name,w.value]
  end

  def guarded_query(fn)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    guard = fn.body.body.first
    return unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.one?
    return if guard.breadth_first_search { |n| %i[block_node return_node yield_node rescue_node].include?(n.type) }
    call = guard.statements.body.first
    return unless Prism::CallNode === call && call.name == :find_by && !call.safe_navigation?
    node = call.receiver
    chain = []
    while Prism::CallNode === node
      return unless %i[joins merge where order distinct].include?(node.name) && !node.safe_navigation?
      chain << node.name
      node = node.receiver
    end
    chain.reverse if node.nil? && !chain.empty?
  end

  def select(fn,types)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    branch = fn.body.body.first
    return unless Prism::IfNode === branch && Prism::LocalVariableWriteNode === branch.predicate
    return unless branch.statements&.body&.one? && Prism::ElseNode === branch.subsequent && branch.subsequent.statements&.body&.one?
    filter = branch.statements.body.first
    return unless Prism::IfNode === filter && !filter.subsequent && filter.statements&.body&.one?
    result = filter.statements.body.first
    return unless Prism::LocalVariableReadNode === result && result.name == branch.predicate.name
    return if filter.predicate.breadth_first_search { |n| n.type.to_s.include?("write") || %i[return_node block_node yield_node].include?(n.type) }
    calls = [branch.predicate.value,branch.subsequent.statements.body.first]
    return unless calls.all? { |c| Prism::CallNode === c && !c.receiver && !c.arguments && !c.block && types[c.name] }
    calls.map(&:name)
  end
end
