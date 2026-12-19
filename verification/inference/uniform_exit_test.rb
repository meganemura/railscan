require_relative "uniform_exit"
def scan(src)
  tree = Prism.parse("def f; #{src}; end")
  raise src unless tree.success?
  UniformExit.scan(tree.value.statements.body.first)
end
raise unless scan("return g(a) if x; g(k: y)")[:sites].size == 2
raise unless scan("unless x; g; else; g; end")[:sites].size == 2
raise unless scan("if x; g; elsif y; g; else; g; end")[:sites].size == 3
raise unless scan("a.each { return g if y }; g")[:sites].size == 2
["if x; g; end","return if x; g","return h if x; g","g(*x)","g(**x)",
 "g { break }","begin; g; ensure; return h; end","a.each { return nil }; g"].each do |src|
  raise src if scan(src)
end
puts "uniform exits OK"
raise unless scan("g; rescue A; g; rescue B; g")[:sites].size == 3
raise unless scan("h; rescue A; g; else; g")[:sites].size == 2
raise if scan("return h if x; g; rescue A; g; else; g")
raise if scan("g; rescue A; h")
raise if scan("g; rescue A; retry")
raise if scan("g; rescue A; g; ensure; h")
