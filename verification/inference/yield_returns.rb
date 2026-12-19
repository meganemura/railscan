# frozen_string_literal: true

# A guarded return of the unchanged input contributes its incoming domain.
# A final recursive call contributes the callee's normal exits, not its inputs.
module YieldReturns
  module_function
  def equation(row,answers,positions)
    body = row[:node].body
    return unless Prism::StatementsNode === body && !body.body.empty?
    owner,_,name = row[:key]
    arg = row[:node].parameters.requireds.first.name
    eq = Inference::Equation.new([],[],[])
    body.body.each_with_index do |node,i|
      guard = i < body.body.size-1
      if guard
        return unless Prism::IfNode === node && !node.subsequent &&
          Prism::InstanceVariableReadNode === node.predicate && node.statements&.body&.one?
        node = node.statements.body.first
      end
      if Prism::ReturnNode === node && node.arguments&.arguments&.one?
        node = node.arguments.arguments.first
      elsif CountRegion.ordinary?(node) && !node.receiver && node.name == :raise &&
          node.arguments&.arguments&.one? && Prism::ConstantReadNode === node.arguments.arguments.first
        next
      elsif guard
        return
      end
      if Prism::LocalVariableReadNode === node && node.name == arg
        eq.values.concat(answers.fetch(name).values.to_a)
      elsif CountRegion.ordinary?(node) && !node.receiver && node.arguments&.arguments&.one? &&
          Prism::LocalVariableReadNode === (v = node.arguments.arguments.first) && v.name == arg &&
          answers[node.name]&.settled? && ArrayReader.reached?(positions,row[:path],node,"#{owner}##{node.name}")
        eq.dependencies << node.name
      else
        return
      end
    end
    eq
  end

  def solve(owner,local,answers,positions,updates,proof)
    graph = {}
    answers.each do |name,answer|
      defs = local.select { _1[:key].last == name }
      next unless answer.settled? && defs.one? && defs.first[:types].last == "untyped"
      eq = equation(defs.first,answers,positions)
      graph[name] = eq if eq
    end
    Inference::ResultGraph.new(graph).solve.each do |name,result|
      key = [owner,:return,name]
      next unless result.settled? && !updates.key?(key)
      updates[key] = result.values.to_a.sort.join(" | ")
      proof << {key:,graph:graph.transform_values(&:to_h),sources:local.map { _1.values_at(:path,:sha,:site) },
        requires:"unchanged formal, no hidden calls, standard raise; termination not inferred"}
    end
  end
end
