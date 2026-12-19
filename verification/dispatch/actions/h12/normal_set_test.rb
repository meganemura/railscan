require_relative "normal_set"
tests={
  "x && true"=>%i[false nil true],
  "x || false"=>%i[false unknown],
  "false && x"=>[:false],
  "true || x"=>[:true],
  "return nil if x; true"=>%i[nil true],
  "if x; false; end"=>%i[false nil],
  "true unless x"=>%i[nil true],
  "x&.ok"=>%i[nil true],
  "nil || false"=>[:false],
  "begin; true; ensure; return 42; end"=>[:unknown]
}
tests.each do |src,want|
  m=Prism.parse("def f(x); #{src}; end").value.statements.body.first
  got=NormalSet.new{|n|[:true] if n.slice=="x&.ok"}.body(m.body)
  raise [src,got,want].inspect unless got.sort==want.sort
end
p tests.size
