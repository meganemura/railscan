# frozen_string_literal: true
require_relative "batch_fold"

module BatchContext
  module_function

  # Scope to a single invocation. Other callers, especially framework
  # dispatches, cannot be covered by a sample of argument expressions.
  def specialize(caller_fn,methods,model,boot,rows)
    owner = model.fetch("name")
    return unless Prism::StatementsNode === caller_fn.body && caller_fn.body.body.one?
    lookup = caller_fn.body.body.first
    return unless CountRegion.ordinary?(lookup) && lookup.name == :[]
    call = lookup.receiver
    return unless CountRegion.ordinary?(call) && !call.receiver && call.arguments&.arguments&.one?
    arg = call.arguments.arguments.first
    return unless Prism::ArrayNode === arg && arg.elements.any? && arg.elements.all? { Prism::IntegerNode === _1 }
    edge = TxNormal.match(call,rows,"::#{owner}.#{call.name}") or return
    candidates = methods.select { _1.name == call.name && _1.receiver }
    return unless candidates.one?
    callee = candidates.first
    params = callee.parameters
    return unless params && params.requireds.one? && params.compact_child_nodes == params.requireds
    formal = params.requireds.first
    return unless Prism::RequiredParameterNode === formal
    fact = BatchFold.derive(callee,model,rows,boot) or return
    {caller:caller_fn.name,line:caller_fn.location.start_line,site:edge,source:Digest::SHA256.hexdigest(caller_fn.slice),
     callee:call.name,formal:formal.name,type:"::Array[::Integer]",fact:,verified:false,
     requires:"only for this array literal at method entry and this exact target, no global parameter claim"}
  end
end
