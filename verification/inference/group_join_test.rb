# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
flow = DeliveryState.new(root,controllers:true)
models = flow.facts.fetch("models")
expected = {
  visible:"(::Hash[::Integer, ::Integer])?",
  custom:"(::Hash[::Integer?, ::Integer] | ::Hash[::TypedId?, ::Integer])?",
  count_for:"::Integer",optional:"::Integer?"
}.transform_keys { ["::TotalsController",:return,_1] }
Dir[File.join(File.dirname(File.dirname(file)), "*", "report.json")].each do |path|
  step = JSON.parse(File.read(path))
  sites = step.fetch("positions")
  deps = step.fetch("updated").select { |k,_| k[1] == "return" }.to_h { |(owner,kind,name),value| [[owner,kind.to_sym,name.to_sym],value] }
  state = {}
  proof = []
  MergeDomains.add(state,proof,GroupTap.solve(flow.rows,models,sites,deps),:group_tap)
  solve = lambda do |sources|
    GroupProjection.solve(root,flow.rows,flow.instance_variable_get(:@spaces),flow.instance_variable_get(:@storage),
      sites,sources,proof.last,models,join:true)
  end
  values,trace = solve.call(state)
  if ENV["GROUP_JOIN"] == "after"
    saved = step.fetch("evidence").find { _1["group"] == "group_projection" }
    raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([values.to_a,trace]))
  end
  next unless path == file
  raise values.inspect unless values == expected
  raise unless trace.first[:origins].map { _1[:writers].size }.sort == [2,3]
  {by_quantity:%i[visible count_for],opaque:%i[custom optional],counts:%i[custom optional],summary_for:%i[visible count_for]}.each do |source,removed|
    others = solve.call(state.reject { |k,_| k.last == source }).first
    raise unless others == expected.reject { |k,_| removed.include?(k.last) }
  end
end
