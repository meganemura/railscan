require_relative "exit_slice"
def derive(expr)
  node = Prism.parse("def probe(x); #{expr}; end").value.statements.body.first
  ExitSlice.independent(node.body)
end
raise unless derive('a = 1 + x; "ok"') == ["::String"]
raise unless derive('return false if x; a = 1 + x; "ok"') == ["false","::String"]
raise if derive('a = 1 + x; a') || derive('a = 1 + x; helper(a)')
raise if derive('x.each { return x }; "ok"') || derive('return x if x; "ok"')
raise if derive('begin; "ok"; ensure; return x; end')
puts "literal exit checks OK"
