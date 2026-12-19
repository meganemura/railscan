require_relative "lower"
require "open3"
src = "def f(xs); x = 0; xs.each { |v| x += 1 }; x; end"
obj = Object.new
obj.singleton_class.class_eval(src)
rows = []
expected = []
[src,src.sub("+= 1","+= 2"),src.sub("+= 1","= nil"),
 src.sub("|v|","|x|")].each do |code|
  parse = Prism.parse(code)
  raise unless parse.success?
  lower = Lower.new(Digest::SHA256.hexdigest(code))
  actual = lower.expr(parse.value.statements.body.first.body)
  each_key,add_key = lower.sites
  raise unless each_key.include?(":each:") && (code != src || add_key.include?(":+:"))
  (code == src ? (0..64) : [2]).each do |size|
    rows << JSON.generate(actual:,eachKey:each_key,addKey:add_key.to_s,size:)
    v = {"num"=>{"i"=>obj.f(Array.new(size))}}
    expected << (code == src ? [{"normal"=>{"v"=>v}},v] : false)
  end
end
out,status = Open3.capture2("lean","--run","CounterCheck.lean",stdin_data:rows.join("\n")+"\n")
abort out unless status.success?
raise unless out.lines.map { |l| JSON.parse(l) } == expected
xs = [nil]
def xs.each
  2.times { yield nil }
end
raise unless obj.f(xs) == 2 && xs.length == 1
puts "Counter MRI 65, tree refusals 3, overridden each counterexample 1"
