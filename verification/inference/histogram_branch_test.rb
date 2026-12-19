# frozen_string_literal: true
require_relative "histogram_alias"
raise unless ARGV.size == 2
ARGV.each do |file|
  a,b = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  src = a["source"]
  before,after = a["before"],b["after"]
  rows = before["calls"].map { _1.transform_keys(&:to_sym) }
  run = lambda do |text|
    classes = Prism.parse(text).value.statements.body
    HistogramAlias.derive(classes.last.body.body.first,classes[-2].body.body.first,"Order",a["model"],rows,a["boot"],standard_tuple:true,recompute:true)
  end
  raise unless run.call(src)[:result] == "(::Integer | ::Symbol)?"
  raise unless run.call(src.sub("other[1]","other[2]"))[:effects].last.last == [[2,"::Integer"],[3,"::Symbol"]]
  raise unless run.call(src.sub("other[1]","other[0]"))[:result] == "::Integer?"
  raise unless run.call(src.sub(" && flag",""))[:result] == "::Symbol?"
  raise if run.call(src.sub("other && flag","other || flag"))
  raise if run.call(src.sub("other && flag","other && external"))
  raise if run.call(src.sub("other = pair","other = rows"))
  raise unless b["proposed"].include?("def conditional_count: (untyped flag)")
  raise unless [before,after].all? { _1["failed"].empty? } && before["diagnostics"] == after["diagnostics"]
  x,y = [before,after].map { |s| s["calls"].map { _1.values_at("line","name","kind","reached") } }
  h,k = [before,after].map { |s| s["results"].map { _1.values_at("line","name","body") } }
  raise unless y-x == [[59,"succ","typed",["::Integer#succ","::Symbol#succ"]]] && x-y == [[59,"succ","untyped",[]]]
  raise unless k-h == [[58,"conditional_successor","(::Integer | ::Symbol | nil)"]] && h-k == [[58,"conditional_successor","untyped"]]
  p [x.size,x.count { _1[2] == "typed" },y-x,k-h]
end
