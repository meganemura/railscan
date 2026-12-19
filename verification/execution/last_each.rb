require_relative "lower"
require "open3"
def encode(x)
  x.nil? ? "null" : {"num"=>{"i"=>x}}
end
expected = []
inputs = []
counts = Hash.new(0)
%w[return break next raise].each do |action|
  0.upto(5) do |n|
    [nil,0,1].repeated_permutation(n) do |xs|
      stmt = action == "raise" ? 'raise "stop"' : "#{action} x"
      src = "def test; #{xs.inspect}.each { |x| @seen = x; #{stmt} if x }; 9; end"
      ast = Prism.parse(src)
      raise unless ast.success?
      inputs << JSON.generate(Lower.new(Digest::SHA256.hexdigest(src)).expr(ast.value.statements.body.first.body))
      obj = Object.new
      obj.singleton_class.class_eval(src)
      result = begin
        v = obj.test
        counts[v == 9 ? :through : :returned] += 1
        {"normal"=>{"v"=>encode(v)}}
      rescue RuntimeError => e
        raise unless e.message == "stop"
        counts[:raised] += 1
        {"raised"=>{"e"=>{"str"=>{"s"=>e.message}}}}
      end
      expected << [result,encode(obj.instance_variable_get(:@seen))] << ["unknown","null"]
    end
  end
end
out,status = Open3.capture2("lean","--run","LastFixture.lean",stdin_data:inputs.join("\n")+"\n")
abort out unless status.success?
actual = out.lines.map { |line| JSON.parse(line) }
raise [actual.size,expected.size,expected.zip(actual).find { |x,y| x != y }].inspect unless expected == actual
puts [inputs.size,counts].inspect
