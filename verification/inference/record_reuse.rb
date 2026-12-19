# frozen_string_literal: true
require_relative "normal_tail_graph"

# A conditional summary for a record selected from an association or
# created from a fresh attributes hash. Never specialize the helper globally.
module RecordReuse
  module_function
  def local?(n,name)
    Prism::LocalVariableReadNode === n && n.depth.zero? && n.name == name
  end

  def plain?(n,name)
    Prism::CallNode === n && n.name == name && !n.block && !n.safe_navigation?
  end

  def summary(row)
    fn = row[:fn]
    return unless Prism::SelfNode === fn.receiver && Prism::StatementsNode === fn.body && fn.body.body.size == 3
    return unless fn.parameters&.requireds&.one? && fn.parameters.compact_child_nodes == fn.parameters.requireds
    param = fn.parameters.requireds.first
    return unless Prism::RequiredParameterNode === param
    write,guard,create = fn.body.body
    return unless Prism::LocalVariableWriteNode === write && write.name != param.name
    last = write.value
    return unless plain?(last,:last) && !last.arguments
    association = last.receiver
    return unless Prism::CallNode === association && !association.arguments && !association.block && !association.safe_navigation?
    access = association.receiver
    return unless plain?(access,:[]) && local?(access.receiver,param.name) && access.arguments&.arguments&.one?
    key = access.arguments.arguments.first
    return unless Prism::SymbolNode === key
    return unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.one?
    ret = guard.statements.body.first
    return unless Prism::ReturnNode === ret && ret.arguments&.arguments&.one? && local?(ret.arguments.arguments.first,write.name)
    cond = guard.predicate
    cond = cond.left while Prism::AndNode === cond
    return unless local?(cond,write.name)
    return if guard.predicate.breadth_first_search do |n|
      n.type.to_s.match?(/write|target|block|lambda|yield|return|rescue|def_node/)
    end
    return unless plain?(create,:create!) && Prism::ConstantReadNode === create.receiver &&
      create.receiver.name.to_s == row[:key].first && create.arguments&.arguments&.one? && local?(create.arguments.arguments.first,param.name)
    {method:row[:key],source:row[:digest],field:key.unescaped.to_sym,association:association.name,
      read:NormalTailGraph.site(row,last),create:NormalTailGraph.site(row,create),guard:guard.location.start_offset}
  end

  def specialize(row,summary,facts,blocks:false)
    fn = row[:fn]
    return unless summary && row[:key].take(2) == summary[:method].take(2) && Prism::StatementsNode === fn.body
    call = fn.body.body.last
    return unless plain?(call,summary[:method].last) && !call.receiver && call.arguments&.arguments&.one?
    hash = call.arguments.arguments.first
    return unless Prism::KeywordHashNode === hash || Prism::HashNode === hash
    return unless hash.elements.all? { |arg| Prism::AssocNode === arg && Prism::SymbolNode === arg.key }
    keys = hash.elements.map { _1.key.unescaped.to_sym }
    return unless keys.uniq == keys && keys.include?(summary[:field])
    site = NormalTailGraph.site(row,call)
    proof = facts[site] or return
    return unless proof[:summary] == summary && proof[:dispatch_complete] == true &&
      proof[:element] == summary[:method].first && proof[:dependencies]&.any?
    nodes = [fn]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.any? { |n| !n.equal?(fn) && %i[lambda_node def_node begin_node yield_node rescue_modifier_node].include?(n.type) }
    nested = nodes.grep(Prism::BlockNode)
    return if nested.any? && (!blocks || nested.any? { |n| n.breadth_first_search { |b| %i[return_node break_node next_node redo_node].include?(b.type) } })
    returns = nodes.grep(Prism::ReturnNode)
    return unless returns.all? { |n| !n.arguments || (n.arguments.arguments.one? && Prism::NilNode === n.arguments.arguments.first) }
    types = ["::#{proof[:element]}"]
    types << "nil" if returns.any?
    row.except(:fn).merge(site:,types:,argument_keys:keys,call_result:types.first,
      blocks:nested.map { _1.location.start_offset },returns:returns.map { _1.location.start_offset },proof:,verified:false)
  end
end
