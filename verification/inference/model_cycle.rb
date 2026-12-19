# frozen_string_literal: true
require_relative "result_graph"

module ModelCycle
  module_function
  def expression(node,row,positions,models,eq)
    if Prism::ConstantReadNode === node && models.one? { _1 == "::#{node.name}" }
      eq.values << "singleton(::#{node.name})"
    elsif CountRegion.ordinary?(node) && !node.receiver && !node.arguments &&
        ArrayReader.reached?(positions,row[:path],node,"#{row[:key].first}##{node.name}")
      eq.dependencies << node.name
    else
      eq.gaps << node.location.start_offset
    end
  end

  def equation(row,positions,models)
    body = row[:node].body
    return unless Prism::StatementsNode === body && !row[:node].parameters
    eq = Inference::Equation.new([],[],[])
    body.body[0...-1].each do |branch|
      return unless ((Prism::IfNode === branch && !branch.subsequent) ||
        (Prism::UnlessNode === branch && !branch.else_clause)) &&
        Prism::InstanceVariableReadNode === branch.predicate && branch.statements&.body&.one?
      exit_node = branch.statements.body.first
      if Prism::ReturnNode === exit_node && exit_node.arguments&.arguments&.one?
        expression(exit_node.arguments.arguments.first,row,positions,models,eq)
      elsif CountRegion.ordinary?(exit_node) && !exit_node.receiver && exit_node.name == :raise &&
          exit_node.arguments&.arguments&.one? && Prism::ConstantReadNode === exit_node.arguments.arguments.first
        next
      else
        return
      end
    end
    expression(body.body.last,row,positions,models,eq)
    eq
  end

  def solve(rows,positions,models,updates,proof)
    rows.group_by { _1[:key].take(2) }.each do |(owner,kind),local|
      next unless kind == :instance
      graph = {}
      sources = {}
      local.group_by { _1[:key].last }.each do |name,defs|
        next unless defs.one? && defs.first[:types] == ["untyped"]
        eq = equation(defs.first,positions,models)
        next unless eq && eq.gaps.empty?
        graph[name] = eq
        sources[name] = defs.first.values_at(:path,:sha,:site)
      end
      Inference::ResultGraph.new(graph).solve.each do |name,result|
        next unless result.settled? && graph[name].dependencies.any?
        updates[[owner,:return,name]] = result.values.to_a.sort.join(" | ")
        proof << {owner:,name:,values:result.values.to_a,sources:,graph:graph.transform_values(&:to_h),
          requires:"ordinary constant lookup, unique self dispatch, Kernel raise; normal exits only, termination not assumed"}
      end
    end
  end
end
