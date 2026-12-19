# frozen_string_literal: true
module WriteIdentity
  module_function

  # The normal value of @x = argument is the argument itself, even when
  # other calls write values of unrelated types into @x. No field claim.
  def solve(rows,storage,state)
    result = {}
    origins = []
    rows.group_by { _1[:key] }.each do |(owner,kind,name),defs|
      next unless kind == :instance && defs.one? && ![:initialize,:perform].include?(name)
      row = defs.first
      next unless row[:types] == ["untyped","untyped"] && row[:member]&.overloads&.one?
      mt = row[:member].overloads.first.method_type
      next unless mt.type_params.empty? && mt.type.required_positionals.one?
      params = row[:node].parameters&.compact_child_nodes
      next unless params&.one? && Prism::RequiredParameterNode === params.first
      body = row[:node].body
      next unless Prism::StatementsNode === body && body.body.one?
      write = body.body.first
      next unless Prism::InstanceVariableWriteNode === write && IdentityExit.same?(write.value,params.first.name)
      next unless storage[[owner,:instance,write.name]].empty?
      next if state.keys.any? { |o,_,slot| o == owner && [name,write.name].include?(Array(slot).first) }
      key = [owner,:identity,name]
      result[key] = "Input"
      origins << {key:,source:row.values_at(:key,:sha,:path,:site),write:write.slice,
        requires:"unrestricted argument, exact assignment expression, normal return only; no cross-call storage or reader assertion"}
    end
    [result,origins]
  end
end
