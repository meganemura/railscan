# frozen_string_literal: true
require_relative "result_graph"

module PolyScc
  module_function

  # Alpha-rename the sole parameter to Input at each vertex. Only the
  # unchanged binding can cross an edge. A concrete change breaks closure.
  def solve(rows,positions,storage,state)
    graph = {}
    origins = {}
    rows.group_by { _1[:key] }.each do |(owner,kind,id),defs|
      next unless kind == :instance && defs.one? && ![:initialize,:perform].include?(id)
      row = defs.first
      next unless row[:types] == ["untyped","untyped"] && row[:member]&.overloads&.one?
      fn = row[:member].overloads.first.method_type
      next unless fn.type_params.empty? && fn.type.required_positionals.one?
      params = row[:node].parameters&.compact_child_nodes
      next unless params&.one? && Prism::RequiredParameterNode === params.first
      arg = params.first.name
      body = row[:node].body
      next unless Prism::StatementsNode === body
      write = body.body.last
      next unless Prism::InstanceVariableWriteNode === write && storage[[owner,:instance,write.name]].empty?
      next if state.keys.any? { |o,_,slot| o == owner && [id,write.name].include?(Array(slot).first) }
      call = write.value
      next unless CountRegion.ordinary?(call) && !call.receiver && call.arguments&.arguments&.one?
      next unless IdentityExit.same?(call.arguments.arguments.first,arg)
      site = ConstructorBranches.hit(positions,row,call,call.name.to_s,"#{owner}##{call.name}")
      next unless site
      guards = body.body[0...-1]
      seeds = guards.map do |branch|
        next unless (Prism::IfNode === branch && !branch.subsequent) ||
          (Prism::UnlessNode === branch && !branch.else_clause)
        next unless Prism::InstanceVariableReadNode === branch.predicate && branch.statements&.body&.one?
        ret = branch.statements.body.first
        next unless Prism::ReturnNode === ret && ret.arguments&.arguments&.one?
        value = ret.arguments.arguments.first
        next :input if IdentityExit.same?(value,arg)
        :nil if Prism::NilNode === value
      end
      next if seeds.include?(nil)
      key = [owner,id]
      graph[key] = Inference::Equation.new(seeds,[[owner,call.name]],[])
      origins[key] = {source:row.values_at(:key,:sha,:path,:site),arg:,guards:guards.map(&:slice),site:,write:write.slice}
    end
    answers = Inference::ResultGraph.new(graph).solve
    values = {}
    answers.each do |(owner,id),answer|
      next unless answer.settled? && answer.values.include?(:input)
      values[[owner,:parametric,id]] = answer.values.include?(:nil) ? "Input?" : "Input"
    end
    [values,[{graph:graph.map { |k,v| [k,v.to_h] },origins:origins.to_a,
      results:answers.map { |k,v| [k,v.values.to_a,v.gaps.to_a] },
      requires:"exact self dispatch and unchanged argument on every edge; normal exits only, no guarantee of termination or stored type; revoke on source, dispatch or binding change"}]]
  end
end
