# frozen_string_literal: true
module GroupProjection
  module_function

  # Compute method contracts from internal field equations without requiring
  # the checker to propagate an instance variable guard. Preserve all facts.
  def solve(root,rows,spaces,storage,positions,state,group,models,join:false)
    local = state.dup
    trace = []
    MergeDomains.add(local,trace,GroupStorage.solve(root,rows,spaces,storage,positions,state,group,models,join:join),:group_storage)
    MergeDomains.add(local,trace,GroupRead.solve(rows,positions,local,trace.first),:group_read)
    return [{},trace] unless trace.all? { _1[:conflicts].empty? }
    methods = trace.flat_map { _1[:claims] }.select { |k,_| k[1] == :return }
    return [{},trace] unless methods.map(&:first).uniq.size == methods.size
    [methods.to_h,trace]
  end
end
