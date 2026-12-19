require_relative "literal_container"
def result(src)
  t = Prism.parse("def f(x); #{src}; end")
  raise unless t.success?
  LiteralContainer.result(t.value.statements.body.first)
end
raise unless result('{ "a" => "#{x}" }')=="::Hash[::String, ::String]"
raise unless result('[{a: 1},{b: 2}]')=="::Array[::Hash[::Symbol, ::Integer]]"
raise if result("return 1 if x; [1]")
raise if result('[1, "x"]')
raise if result("[*x]")
raise if result("{**x}")
raise if result("[]")
raise if result('["#{return x}"]')
