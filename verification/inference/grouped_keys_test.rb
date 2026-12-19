# frozen_string_literal: true
require_relative "grouped_keys"
raise unless ARGV.size == 2
ARGV.each do |file|
  a,b,c = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  before,after = a.fetch("before"),b.fetch("after")
  rows = before["calls"].map { _1.transform_keys(&:to_sym) }
  src = a["source"]
  derive = lambda do |text,calls=rows|
    fn = Prism.parse(text).value.statements.body.last.body.body.first
    GroupedKeys.derive(fn,"Order",a["model"],calls,a["boot"])
  end
  raise unless derive.call(src)[:result] == "::Array[::Integer]"
  raise if derive.call(src.sub("if details","if other"))
  raise if derive.call(src.sub("details ?","other ?"))
  raise if derive.call(src.sub("if details","if details.enabled?").sub("details ?","details.enabled? ?"))
  raise if derive.call(src.sub("groups[row.sku.to_s]","groups[row.quantity.to_s]"))
  raise if derive.call(src.sub("groups[key].size","groups[other].size"))
  raise if derive.call(src.sub("groups = {}","groups = external"))
  raise if derive.call(src,rows.reject { _1[:name] == "to_s" })
  raise unless before["diagnostics"] == after["diagnostics"] && [before,after].all? { _1["failed"].empty? }
  x,y = [before,after].map { |s| s["calls"].map { _1.values_at("line","name","kind","reached") } }
  h,k = [before,after].map { |s| s["results"].map { _1.values_at("line","name","body") } }
  raise unless x == y && k-h == [[50,"grouped","::Array[::Integer]"],[66,"first_group","(::Integer | nil)"]]
  if c
    final = c.fetch("final")
    raise unless final["diagnostics"] == before["diagnostics"] && final["failed"].empty?
    z = final["calls"].map { _1.values_at("line","name","kind","reached") }
    last = final["results"].map { _1.values_at("line","name","body") }
    raise unless z-y == [[67,"succ","typed",["::Integer#succ"]]] && y-z == [[67,"succ","untyped",[]]]
    raise unless last-k == [[67,"total_groups","(::Integer | nil)"]] && k-last == [[67,"total_groups","untyped"]]
    p [z-y,last-k]
  end
  p [x.count { _1[2]=="typed" },x.size,y-x,k-h]
end
