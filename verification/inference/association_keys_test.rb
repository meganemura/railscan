# frozen_string_literal: true
require_relative "association_keys"
raise unless ARGV.size == 2
runs = ARGV.map do |path|
  a,b,c = File.readlines(path).grep(/^\{/).map { JSON.parse(_1) }
  rows = a["before"]["calls"].map { _1.transform_keys(&:to_sym) }
  src = a.fetch("source")
  derive = lambda do |source,calls=rows|
    fn = Prism.parse(source).value.statements.body.last.body.body.first
    AssociationKeys.derive(fn,"Order",a["model"],calls,a["boot"])
  end
  raise unless derive.call(src)[:result] == "::Hash[::String, ::Integer]"
  raise unless derive.call(src.gsub("row.sku.to_s","row.sku"))[:key] == "::String?"
  raise if derive.call(src.sub("row.sku.to_s","row.sku"))
  raise if derive.call(src.sub("next if","return if"))
  raise if derive.call(src,rows.reject { _1[:name] == "to_s" })
  raise if derive.call(src.sub("totals = {}","totals = input"))
  a["model"]["attributes"].find { _1["name"] == "sku" }["reads"] = "::Money?"
  raise if derive.call(src)
  before,after = a.fetch("before"),b.fetch("after")
  raise unless [before,after].all? { _1["failed"].empty? } && before["diagnostics"] == after["diagnostics"]
  calls = [before,after].map { |s| s["calls"].map { _1.values_at("line","name","kind","reached") } }
  bodies = [before,after].map { |s| s["results"].map { _1.values_at("line","name","body") } }
  p [bodies.last-bodies.first,calls.last-calls.first,calls.first.size,calls.first.count { _1[2] == "typed" }]
  raise unless calls.last-calls.first == [[61,"upcase","typed",["::String#upcase"]]]
  raise unless calls.first-calls.last == [[61,"upcase","untyped",[]]]
  raise unless bodies.last-bodies.first == [[68,"priorities","::Array[[::String, ::Integer]]"]]
  if c
    final = c.fetch("final")
    raise unless final["failed"].empty? && final["diagnostics"] == before["diagnostics"]
    calls << final["calls"].map { _1.values_at("line","name","kind","reached") }
    bodies << final["results"].map { _1.values_at("line","name","body") }
    raise unless bodies.last-bodies[1] == [[72,"best","(::String | nil)"]] && calls.last == calls[1]
    raise unless c["extras"].fetch("tally").fetch("result") == "::Integer"
    p [bodies.last-bodies[1],calls.last-calls[1]]
  end
  [a["boot"],b["fact"],bodies,calls]
end
left,right = runs
raise unless left.take(3) == right.take(3)
left.last.zip(right.last).each do |scarp,steep|
  raise unless scarp-steep == [[27,"compact","typed",["::Array#compact"]]]
  raise unless steep-scarp == [[27,"compact","unknown",[]]]
end
