# frozen_string_literal: true
require_relative "delivery_state"
out = ARGV.fetch(0)
root = "#{out}/overlay"
flow = DeliveryState.new(root,controllers:true)
models = flow.facts.fetch("models")
expected = {["::TotalsController",:return,:refresh]=>"::Hash[::Integer?, ::Integer]"}
%w[scarp steep].each do |checker|
  files = Dir["#{out}/#{checker}-exit/*/report.json"]
  raise if files.empty?
  files.each do |file|
    data = JSON.parse(File.read(file))
    sites = data.fetch("positions")
    deps = data.fetch("updated").select { |k,_| k[1] == "return" }.to_h { |(owner,kind,name),value| [[owner,kind.to_sym,name.to_sym],value] }
    state = {}
    proof = []
    MergeDomains.add(state,proof,GroupTap.solve(flow.rows,models,sites,deps),:group_tap)
    MergeDomains.add(state,proof,GroupProjection.solve(root,flow.rows,flow.instance_variable_get(:@spaces),flow.instance_variable_get(:@storage),sites,state,proof.last,models,join:true),:group_projection)
    claims,trace = AssignmentExit.solve(flow.rows,proof.last)
    saved = data.fetch("evidence").find { _1["group"] == "assignment_exit" }
    raise unless saved.values_at("claims","origins") == JSON.parse(JSON.generate([claims.to_a,trace]))
    raise unless AssignmentExit.solve(flow.rows,proof.last.merge(conflicts:[:source])).first.empty?
    next unless data["state"] == data["updated"]
    raise claims.inspect unless claims == expected
    expected.each { |k,v| raise unless data["state"].to_h[k.map(&:to_s)] == v }
  end
end
def tail_of(source)
  parsed = Prism.parse("def run; #{source}; end")
  raise unless parsed.success?
  AssignmentExit.tail(node:parsed.value.statements.body.first)
end
raise unless tail_of("if enabled; @cache = build; end").last
raise if tail_of("return false if skipped; @cache = build")
raise if tail_of("if enabled; @cache = build; else; nil; end")
raise if tail_of("begin; @cache = build; rescue; nil; end")
