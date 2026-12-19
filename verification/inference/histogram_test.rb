# frozen_string_literal: true
require_relative "histogram"
def sample(values)
  counts = {}
  values.each do |key|
    counts[key] ||= 0
    counts[key] += 1
  end
  counts.sort_by { |_k,v| v }.reverse_each do |pair|
    break if pair[1] >= 3
  end
end
raise unless sample([]) == [] && sample([nil]) == [[nil,1]] && sample([nil,nil,nil]).nil?
raise unless ARGV.size == 2
runs = ARGV.map do |file|
  a,b = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  before = a.fetch("before")
  src = a.fetch("source")
  rows = before["calls"].map { _1.transform_keys(&:to_sym) }
  run = lambda do |text,edges=rows|
    fn = Prism.parse(text).value.statements.body.last.body.body.first
    Histogram.derive(fn,"Order",a["model"],edges,a["boot"])
  end
  raise unless run.call(src)[:result] == "::Array[[::String?, ::Integer]]?"
  raise if run.call(src.sub("break","break 1"))
  raise if run.call(src.sub("counts[row.sku] +=","counts[row.quantity] +="))
  raise if run.call(src.sub("n| n","n| external"))
  raise if run.call(src,rows.reject { _1[:name] == "sku" })
  raise if run.call(src.sub("break","counts.clear; break"))
  after = b.fetch("after")
  raise unless after["results"].last(2).map { _1["body"] } == ["(::Integer | nil)","(::String | nil)"]
  raise unless before["results"].last(2).all? { _1["body"] == "untyped" }
  raise unless [before,after].map { |s| s["results"][0...-2].map { _1.values_at("line","name","body") } }.uniq.one?
  raise unless [before,after].map { |s| s["calls"].map { _1.values_at("line","name","kind","reached") } }.uniq.one?
  p [after["diagnostics"]-before["diagnostics"],after["results"].last(3).map { _1.values_at("name","body") }]
  raise unless before["failed"].empty? && after["failed"].empty? && before["diagnostics"] == after["diagnostics"]
  [a["boot"],b["fact"],after["results"].map { _1.values_at("line","name","body") }]
end
raise unless runs.uniq.one?
