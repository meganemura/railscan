# frozen_string_literal: true
require_relative "histogram"
raise unless ARGV.size == 2
runs = ARGV.map do |path|
  a,b = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  before,after = a.fetch("before"),b.fetch("after")
  raise unless [before,after].all? { _1["failed"].empty? } && before["diagnostics"] == after["diagnostics"]
  raw = a.fetch("raw")
  raise unless raw.lines.grep(/def (ranking|top_code):/) == b["proposed"].lines.grep(/def (ranking|top_code):/)
  rows = before["calls"].map { _1.transform_keys(&:to_sym) }
  defs = Prism.parse(a["source"]).value.statements.body.grep(Prism::ClassNode).flat_map { _1.body.body.grep(Prism::DefNode) }
  producer = defs.find { _1.name == :ranking }
  model = a["model"]
  model["attributes"].find { _1["name"] == "sku" }["reads"] = "::Money?"
  raise if Histogram.derive(producer,"Order",model,rows,a["boot"])
  read = ->(name,calls=rows) { Histogram.count_read(defs.find { _1.name == name },producer,"Order",model,calls,a["boot"]) }
  raise unless read.call(:top_count)[:result] == "::Integer?"
  raise if read.call(:top_code)
  %w[ranking sort_by reverse_each sku each last].each do |method|
    raise if read.call(:top_count,rows.reject { _1[:name] == method })
  end
  bodies = [before,after].map { |s| s["results"].map { _1.values_at("line","name","body") } }
  calls = [before,after].map { |s| s["calls"].map { _1.values_at("line","name","kind","reached") } }
  p [bodies.last-bodies.first,calls.last-calls.first,calls.first.size,calls.first.count { _1[2] == "typed" }]
  raise unless bodies.last-bodies.first == [[50,"next_count","(::Integer | nil)"]]
  raise unless bodies.first-bodies.last == [[50,"next_count","untyped"]]
  raise unless calls.last-calls.first == [[50,"succ","typed",["::Integer#succ"]]]
  raise unless calls.first-calls.last == [[50,"succ","untyped",[]]]
  [a["boot"],b["fact"],bodies,calls]
end
left,right = runs
raise unless left.take(3) == right.take(3)
left.last.zip(right.last).each do |scarp,steep|
  raise unless scarp-steep == [[27,"compact","typed",["::Array#compact"]]]
  raise unless steep-scarp == [[27,"compact","unknown",[]]]
end
