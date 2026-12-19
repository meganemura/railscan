# frozen_string_literal: true
require_relative "histogram_alias"
raise unless ARGV.size == 2
ARGV.each do |file|
  a,b = File.readlines(file).grep(/^\{/).map { JSON.parse(_1) }
  before,after = a.fetch("before"),b.fetch("after")
  rows = before["calls"].map { _1.transform_keys(&:to_sym) }
  derive = lambda do |src|
    classes = Prism.parse(src).value.statements.body
    HistogramAlias.derive(classes.last.body.body.first,classes[-2].body.body.first,"Order",a["model"],rows,a["boot"],standard_tuple:true,recompute:true)
  end
  src = a["source"]
  (-4..5).each do |i|
    [nil,1,:new].each do |value|
      proof = derive.call(src.sub("other[0] = :hidden","other[#{i}] = #{value.inspect}"))
      pair = ["key",2]
      other = pair
      begin
        other[i] = value
      rescue IndexError
        raise if proof
        next
      end
      expected = pair.last.nil? ? "nil" : "::#{pair.last.class}?"
      raise [i,value,proof].inspect unless proof[:result] == expected
    end
  end
  raise if derive.call(src.sub("if other","if enabled"))
  raise if derive.call(src.sub("other[0] = :hidden","other[0] = external"))
  raise unless b["facts"].values.map { _1["result"] } == ["::Integer?","::Symbol?","::Symbol?"]
  raise unless before["diagnostics"] == after["diagnostics"] && [before,after].all? { _1["failed"].empty? }
  x,y = [before,after].map { |s| s["calls"].map { _1.values_at("line","name","kind","reached") } }
  h,k = [before,after].map { |s| s["results"].map { _1.values_at("line","name","body") } }
  raise unless y-x == [[74,"succ","typed",["::Integer#succ"]],[75,"succ","typed",["::Symbol#succ"]]]
  raise unless x-y == [74,75].map { [_1,"succ","untyped",[]] }
  raise unless k-h == [[74,"tagged_successor","(::Integer | nil)"],[75,"changed_successor","(::Symbol | nil)"]] && (h-k).all? { _1.last == "untyped" }
  p [y-x,k-h]
end
