# frozen_string_literal: true
require_relative "variadic_join"
src = 'module M; def f(*xs); xs; end; def g; f("x", read); end; end'
pairs = ['f("x", read)',"read"].map do |s|
  name = s.split("(").first
  i = src.index(s)
  row = {"kind"=>"typed","method_decls"=>["::M#"+name],"return_type"=>name=="read" ? "(::Integer | nil)" : "untyped"}
  [[i,i+s.size,name],row,row.dup]
end
check = ->(s,p) { VariadicJoin.collect(s,"f",p) }
raise unless check.call(src,pairs)[2].first[:args].map { _1[:types] } == [["::String"],["::Integer","nil"]]
raise if check.call(src,pairs+pairs)
raise if check.call(src+"; f(external)",pairs)
raise if check.call(src.sub("read","*foo"),pairs)
raise if check.call(src.sub("read","a: 1"),pairs)
raise if check.call(src+"; send(:f, nil)",pairs)
pairs.last.last["return_type"] = "::Integer"
raise if check.call(src,pairs)
