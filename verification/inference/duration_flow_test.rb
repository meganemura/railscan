require_relative "duration_flow"

def record(expr)
  tree = Prism.parse("def f; x = budget; { open: #{expr}, read: x }; end")
  raise unless tree.success?
  DurationFlow.record(tree.value.statements.body.first,"budget",["LIMIT"])
end
raise unless record("[x, LIMIT.to_f].min")=="{ open: (::ActiveSupport::Duration | ::Float), read: ::ActiveSupport::Duration }"
raise if record("[x, OTHER.to_f].min")
raise if record("[x, LIMIT.to_f].min(2)")
raise if record("[x, LIMIT.to_f].min { break nil }")
raise if record("[x, LIMIT.to_f, 0].min")
if defined?(ActiveSupport::Duration)
  d = ActiveSupport::Duration
  results = [1,5].map do |x|
    value = (1.25 + d.seconds(x)) - 1.25
    raise unless value.class==d && value.positive?
    [value,d.seconds(2).to_f].min.class
  end
  raise unless results==[d,Float]
end
