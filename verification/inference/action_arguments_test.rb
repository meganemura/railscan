# frozen_string_literal: true
require_relative "action_arguments"
_,_,rows,models = TailComposition.inventory(*ARGV)
api = RoleContracts.index(ARGV.last)
roles = RoleContracts.solve(rows,models,api)
initial = ActionArguments.model_inputs(rows,models,roles)
p initial.map { |p| [p[:action][:key],p[:args],p[:stores],p[:unknown]] }
raise unless initial.size == 4 && initial.sum { _1[:stores].size } == 3
raise unless initial.sum { _1[:unknown].size } == 3
raise unless ActionArguments.model_inputs(rows,[],roles).empty?
raise unless ActionArguments.model_inputs(rows,models,{}).empty?
