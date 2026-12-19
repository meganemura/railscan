# frozen_string_literal: true
module PolyCall
  module_function

  # Instantiate at the use site, never join all observed arguments into
  # a restriction on future callers.
  def solve(rows,positions,state,group)
    output = {}
    origins = []
    return [output,origins] unless group && group[:group] == :poly_scc && group[:conflicts].empty?
    rows.group_by { _1[:key] }.each do |(owner,kind,id),defs|
      key = [owner,:return,id]
      next unless kind == :instance && defs.one? && id != :initialize && !state.key?(key)
      row = defs.first
      next unless row[:types]&.last == "untyped"
      body = row[:node].body
      next unless Prism::StatementsNode === body && body.body.one?
      call = body.body.first
      next unless CountRegion.ordinary?(call) && !call.receiver && call.arguments&.arguments&.one?
      arg = call.arguments.arguments.first
      value = case arg
              when Prism::StringNode then "::String"
              when Prism::IntegerNode then "::Integer"
              when Prism::SymbolNode then "::Symbol"
              when Prism::TrueNode,Prism::FalseNode then "bool"
              end
      next unless value
      target = [owner,:parametric,call.name]
      generic = state[target]
      next unless %w[Input Input?].include?(generic) && group[:claims].to_h[target] == generic
      site = ConstructorBranches.hit(positions,row,call,call.name.to_s,"#{owner}##{call.name}")
      next unless site
      output[key] = generic == "Input" ? value : "#{value}?"
      origins << {key:,source:row.values_at(:key,:sha,:path,:site),target:,site:,generic:,value:,
        requires:"ordinary literal construction and exact self dispatch; revoke with polymorphic dependency or source"}
    end
    [output,origins]
  end
end
