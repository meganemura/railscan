require_relative "lower"
require "open3"

expected = []
trees = ["xs.each { |v| x += 1 }", "xs.each { |v| x += v }","x += (x = 3)",
         "x += nil", "x += (x = 5; raise 'rhs')"].map do |expr|
  text = "def f(xs); x = 2; #{expr}; x; end"
  tree = Prism.parse(text)
  raise unless tree.success?
  ir = Lower.new(Digest::SHA256.hexdigest(text)).expr(tree.value.statements.body.first.body)
  # A local binding observes x after an exceptional RHS as well.
  [[],[0],[1,2]].each do |values|
    scope = Object.new.instance_eval { binding }
    scope.local_variable_set(:xs,values)
    exit_value = begin
      value = scope.eval("x = 2; #{expr}; x")
      {"normal"=>{"v"=>{"num"=>{"i"=>value}}}}
    rescue TypeError,RuntimeError => e
      {"raised"=>{"e"=>{"str"=>{"s"=>e.is_a?(TypeError) ? "TypeError" : e.message}}}}
    end
    expected << [exit_value,{"num"=>{"i"=>scope.local_variable_get(:x)}}]
  end
  JSON.generate(ir)
end
out,status = Open3.capture2("lean","--run","Compound.lean",stdin_data:trees.join("\n")+"\n")
abort out unless status.success?
actual = out.lines.map { |l| JSON.parse(l) }
raise actual.zip(expected).reject { |a,b| a == b }.inspect unless actual == expected
puts "MRI compound assignment #{actual.size}, raised #{actual.count { |o,_| o.key?("raised") }}"
