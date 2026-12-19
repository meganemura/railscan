# frozen_string_literal: true

module RescueNormal
  module_function

  def derive(row,positions)
    owner,kind,name = row[:key]
    return unless kind == :instance && row[:types]&.last == "untyped" && name != :initialize
    body = row[:node].body
    return unless Prism::BeginNode === body && !body.else_clause && !body.ensure_clause
    return unless body.statements&.body&.one?
    op = body.statements.body.first
    return unless CountRegion.ordinary?(op) && op.name == :persisted? && !op.arguments
    tree = [op]
    tree.each { tree.concat(_1.compact_child_nodes) }
    return unless tree.all? do |n|
      (Prism::CallNode === n && CountRegion.ordinary?(n)) ||
        [Prism::LocalVariableReadNode,Prism::InstanceVariableReadNode,Prism::ArgumentsNode,
         Prism::KeywordHashNode,Prism::AssocNode,Prism::SymbolNode,Prism::SelfNode].any? { _1 === n }
    end
    decl = "::ActiveRecord::Persistence#persisted?"
    return unless ArrayReader.reached?(positions,row[:path],op,decl)
    handlers = []
    clause = body.rescue_clause
    while clause
      return if clause.reference || !clause.statements&.body&.one?
      return unless clause.exceptions.all? { Prism::ConstantReadNode === _1 || (Prism::ConstantPathNode === _1 && _1.slice.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)) }
      value = clause.statements.body.first
      return unless Prism::TrueNode === value || Prism::FalseNode === value
      handlers << [clause.exceptions.map(&:slice),value.location.start_offset,value.slice]
      clause = clause.subsequent
    end
    return if handlers.empty?
    [[owner,:return,name],{source:row.values_at(:key,:path,:site,:sha),handlers:,call:op.location.start_offset,
      axiom:[decl,"bool"],requires:"ordinary AR dispatch at this site, stable exception constants, only normal continuations; recheck on source, receiver or contract change"}]
  end

  def solve(rows,positions)
    state = {}
    proof = []
    rows.each do |row|
      key,witness = derive(row,positions)
      next unless key
      state[key] = "bool"
      proof << witness
    end
    [state,proof]
  end
end
