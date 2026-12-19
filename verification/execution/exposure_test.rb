require_relative "exposure"

cases = {
  "x = 1; xs.each { |v| x = v }; x" => [true,true,true],
  "x = 1; xs.each { |x| x = 0 }; x" => [false,false,false],
  "x = 1; while false; x = 2; end; x" => [true,true,true],
  "x = 1; begin; raise; rescue; x = 3; end; return x" => [true,true,true],
  "x = 1; begin; x; ensure; x = 4; end; x" => [true,true,true],
  "x = 1; f = -> { x = 5 }; f.call; x" => [true,true,true],
  "x = 1; xs.each { x = 2 }; x.to_s" => [true,true,false],
  "x = 1; xs.each { x = 2 }; true" => [true,false,false],
  "x = 1; xs.each { x += 2 }; x" => [true,true,true],
  "xs.each { xs = nil }; xs" => [true,true,true]
}
cases.each do |body,expected|
  source = Prism.parse("def f(xs); #{body}; end")
  raise unless source.success?
  got = Exposure.examine(source.value.statements.body.first)
  raise [body,got,expected].inspect unless got == expected
end
puts "#{cases.size} source controls including dead loop, shadowing and compound updates"
