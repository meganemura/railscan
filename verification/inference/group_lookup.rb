# frozen_string_literal: true
module GroupLookup
  module_function

  # Use only the freshly computed group witness. A Hash[K,Integer]
  # signature in isolation says nothing about the value for missing keys.
  def solve(rows,positions,updates,group)
    result = {}
    evidence = []
    return [result,evidence] unless group && group[:conflicts].empty?
    defs = rows.group_by { _1[:key] }
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && row[:types]&.last == "untyped" && name != :initialize
      body = row[:node].body
      next unless Prism::StatementsNode === body && body.body.one?
      read = body.body.first
      next unless CountRegion.ordinary?(read) && read.name == :[] && read.arguments&.arguments&.one?
      arg = read.arguments.arguments.first
      next unless Prism::LocalVariableReadNode === arg && arg.depth.zero?
      call = read.receiver
      next unless CountRegion.ordinary?(call) && !call.receiver && !call.arguments
      target = [owner,:return,call.name]
      origins = group[:origins].select { _1[:key] == target }
      next unless origins.one? && updates[target] && updates[target] == group[:claims].to_h[target]
      methods = defs[[owner,:instance,call.name]]
      next unless methods&.one? && methods.first[:params].empty?
      site = ConstructorBranches.hit(positions,row,call,call.name.to_s,"#{owner}##{call.name}")
      next unless site
      key = [owner,:return,name]
      result[key] = "::Integer"
      evidence << {key:,source:row.values_at(:key,:sha,:path,:site),site:,target:,origin:origins.first,
        requires:"exact self dispatch, fresh standard Hash with integer counts and default zero on every normal exit, standard [] and no mutation during hashing or equality; revoke on exit, dispatch or key effect change"}
    end
    [result,evidence]
  end
end
