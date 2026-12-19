# frozen_string_literal: true
require_relative "result_graph"

# Return equations over normal exits only. Do not seed a component from a
# previous signature iteration: a retracted call edge must invalidate it.
module NormalScc
  module_function

  def exits(row)
    body = row[:node].body
    return unless Prism::StatementsNode === body
    terms = []
    body.body[0...-1].each do |guard|
      return unless (Prism::IfNode === guard && !guard.subsequent) ||
        (Prism::UnlessNode === guard && !guard.else_clause)
      return unless Prism::LocalVariableReadNode === guard.predicate || Prism::InstanceVariableReadNode === guard.predicate
      return unless guard.statements&.body&.one?
      ret = guard.statements.body.first
      return unless Prism::ReturnNode === ret && ret.arguments&.arguments&.one?
      terms << ret.arguments.arguments.first
    end
    last = body.body.last
    return unless Prism::InstanceVariableWriteNode === last
    terms << last.value
  end

  def solve(rows,positions,state,chain)
    return [{},[]] unless chain && chain[:group] == :chain_exit && chain[:conflicts].empty?
    graph = {}
    evidence = {}
    chain[:claims].each do |key,value|
      next unless state[key] == value
      source = chain[:origins].select { _1[:key] == key }
      next unless source.one?
      graph[key] = Inference::Equation.new([value],[],[])
      evidence[key] = {anchor:source.first}
    end
    candidates = []
    rows.group_by { _1[:key] }.each do |(owner,kind,id),defs|
      key = [owner,:return,id]
      next unless defs.one? && kind == :instance && id != :initialize && !state.key?(key)
      row = defs.first
      next unless row[:types]&.last == "untyped"
      terms = exits(row)
      next unless terms
      eq = Inference::Equation.new([],[],[])
      sites = []
      terms.each do |term|
        if Prism::NilNode === term
          eq.values << "nil"
          next
        end
        if CountRegion.ordinary?(term) && !term.receiver &&
            (!term.arguments || term.arguments.arguments.all? { Prism::LocalVariableReadNode === _1 })
          hit = ConstructorBranches.hit(positions,row,term,term.name.to_s,"#{owner}##{term.name}")
          if hit
            eq.dependencies << [owner,:return,term.name]
            sites << hit
            next
          end
        end
        eq.gaps << [key,term.location.start_offset,term.type]
      end
      graph[key] = eq
      evidence[key] = {source:row.values_at(:key,:sha,:path,:site),sites:}
      candidates << key
    end
    answers = Inference::ResultGraph.new(graph).solve
    result = {}
    candidates.each do |key|
      answer = answers.fetch(key)
      next unless answer.settled? && answer.values.any? { _1 != "nil" }
      normal = answer.values.reject { _1 == "nil" }.sort
      type = normal.map { |s| normal.size > 1 ? "(#{s})" : s }.join(" | ")
      result[key] = answer.values.include?("nil") ? "(#{type})?" : type
    end
    [result,[{equations:graph.map { |k,v| [k,v.to_h] },sources:evidence.to_a,
      results:answers.map { |k,v| [k,v.values.to_a,v.gaps.to_a] },
      requires:"unique stable self dispatch; all normal exits enumerated, no termination guarantee; rebuild after any anchor, dispatch or source change"}]]
  end
end
