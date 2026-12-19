# frozen_string_literal: true
require "prism"

module VoteShape
  module_function
  def lower(body)
    return unless Prism::StatementsNode === body && body.body.size == 4
    first,admin,guard,result = body.body
    return unless Prism::LocalVariableWriteNode === first && Prism::LocalVariableReadNode === result
    local = first.name
    return unless result.name == local
    return unless [admin,guard].all? { Prism::IfNode === _1 && !_1.subsequent && _1.statements }
    return unless admin.predicate.slice == "@user&.is_admin?" && admin.statements.body.one?
    retry_write = admin.statements.body.first
    return unless Prism::LocalVariableOrWriteNode === retry_write && retry_write.name == local
    query = first.value
    return unless Prism::CallNode === query && Prism::CallNode === query.receiver
    model = query.receiver.receiver
    return unless Prism::ConstantReadNode === model
    return unless query.receiver.slice.match?(/\A[A-Z]\w*\.preload\((?:\w+: )?:\w+\)\z/)
    relation = query.receiver.slice
    return unless ["params[:id]","params[:story_id] || params[:id]"].any? do |arg|
      query.slice == "#{relation}.find_by(short_id: #{arg})"
    end
    return unless retry_write.value.slice == "#{relation}.find(params[:id])"
    return unless guard.predicate.slice == "@user && #{local}"
    writes = guard.statements.body
    return unless writes.first&.respond_to?(:name) && writes.first.name == :current_vote=
    return unless writes.all? do |w|
      Prism::CallNode === w && !w.safe_navigation? && w.attribute_write? &&
        Prism::LocalVariableReadNode === w.receiver && w.receiver.name == local
    end
    # A setter argument must not rebind the result or bypass the final read.
    return if guard.statements.breadth_first_search do |n|
      ![Prism::StatementsNode, Prism::CallNode, Prism::ArgumentsNode,
        Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode, Prism::ConstantReadNode,
        Prism::SymbolNode, Prism::AssocNode, Prism::KeywordHashNode, Prism::ArrayNode,
        Prism::NilNode].any? { _1 === n }
    end
    model.slice
  end
end
