# frozen_string_literal: true
require_relative "histogram_alias"
raise unless ARGV.size == 2
ARGV.each do |file|
  a,b = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  before,after = a.fetch("before"),b.fetch("after")
  src = a.fetch("source")
  calls = before["calls"].map { _1.transform_keys(&:to_sym) }
  run = lambda do |text,standard=true,rows=calls|
    classes = Prism.parse(text).value.statements.body
    HistogramAlias.derive(classes.last.body.body.first,classes[-2].body.body.first,"Order",a["model"],rows,a["boot"],standard_tuple:standard)
  end
  raise if run.call(src,false)
  raise unless run.call(src).fetch(:result) == "::Integer?"
  raise unless run.call(src.sub("other[0]","other[-2]"))
  %w[-1 1 2 3 i].each { raise if run.call(src.sub("other[0]","other[#{_1}]")) }
  raise if run.call(src.sub("other = pair","other = rows"))
  raise if run.call(src.sub("other = pair","other = pair; leak(other)"))
  raise if run.call(src.sub("other[0] = :hidden","other.pop"))
  raise if run.call(src,true,calls.reject { _1[:name]=="[]=" })
  raise unless [before,after].all? { _1["failed"].empty? } && before["diagnostics"] == after["diagnostics"]
  raise unless b.fetch("facts").keys == ["tagged_count"]
  x,y = [before,after].map { |s| s["calls"].map { _1.values_at("line","name","kind","reached") } }
  h,k = [before,after].map { |s| s["results"].map { _1.values_at("line","name","body") } }
  raise unless y-x == [[74,"succ","typed",["::Integer#succ"]]] && x-y == [[74,"succ","untyped",[]]]
  raise unless k-h == [[74,"tagged_successor","(::Integer | nil)"]] && h-k == [[74,"tagged_successor","untyped"]]
  p [x.size,x.count { _1[2] == "typed" },y-x,k-h]
end
