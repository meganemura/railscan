# frozen_string_literal: true

module LazyReader
  module_function

  # No explicit return, block or rescue can bypass the final field read.
  # Even if the helper raises, there is no competing normal value.
  def summarize(reader,field,local)
    body = reader[:node].body
    return unless Prism::StatementsNode === body && body.body.size == 2
    branch,last = body.body
    return unless NormalizedCount.field?(last,field) && Prism::IfNode === branch &&
      !branch.subsequent && branch.statements&.body&.one?
    test = branch.predicate
    return unless CountRegion.ordinary?(test) && test.name == :nil? && !test.arguments &&
      Prism::InstanceVariableReadNode === test.receiver
    op = branch.statements.body.first
    return unless CountRegion.ordinary?(op) && !op.receiver && !op.arguments
    targets = local.select { _1[:key].last == op.name }
    return unless targets.one? && !targets.first[:node].parameters
    {reader:reader.values_at(:path,:sha,:site),guard:test.slice,call:op.location.start_offset,
      callee:targets.first.values_at(:path,:sha,:site),field:,
      requires:"closed self dispatch, complete writer summary at normal boundaries, no observation during normalization"}
  end
end
