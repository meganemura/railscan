require_relative "aggregate_math"

def outcome(expr,grouped:false)
  tree = Prism.parse(expr)
  raise unless tree.success?
  AggregateMath.new({STEP:[:int]}, {rows:[:relation]}, ["score"], [:older], {}, grouped:).infer(tree.value.statements.body.first)
end

raise unless outcome("rows.minimum(:score)")==[:float,:nil]
raise unless outcome("self.score = (rows.maximum(:score) || 0) + STEP").sort==[:float,:int]
raise unless outcome("rows.older(self).count + 1")==[:int]
raise unless outcome("100 * rows.count.to_f / rows.count")==[:float]
raise if outcome("rows.minimum(:score) + STEP")
raise if outcome("rows.maximum(:unknown) || 0")
raise if outcome("rows.count",grouped:true)
raise if outcome("rows.group(:id).count")
raise if outcome("self.score = (rows.minimum(:score) || input) - STEP")
raise if outcome("rows&.count")
raise if outcome("rows.minimum(:score) { 0 }")
raise unless (100 * 1.to_f / 0).infinite?
