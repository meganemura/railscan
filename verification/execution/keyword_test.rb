require_relative "lower"
require "open3"

class KeywordFixture
  def sink(**kw) = kw
  def encode(v)
    case v
    when nil then "null"
    when Hash then {"hash"=>{"keyword"=>false,"entries"=>v.flat_map { |k,x| [encode(k),encode(x)] }}}
    when Integer then {"num"=>{"i"=>v}}
    when Symbol then {"sym"=>{"s"=>v.to_s}}
    when String then {"str"=>{"s"=>v}}
    else raise TypeError
    end
  end
  def run(code,mode)
    entries = {b:6,a:7,"a"=>8}
    h = case mode
        when :nil then nil
        when :empty then {}
        when :hash then entries
        else
          owner = self
          o = Object.new
          o.define_singleton_method(:to_hash) do
            owner.instance_variable_set(:@converted,owner.instance_variable_get(:@step))
            raise "conversion" if mode == :raise
            mode == :wrong ? 3 : entries
          end
          o
        end
    result = begin
      value = eval(code,binding)
      {"normal"=>{"v"=>encode(value)}}
    rescue TypeError,RuntimeError => e
      raise unless mode == :wrong && TypeError === e || mode == :raise && e.message == "conversion"
      {"raised"=>{"e"=>encode(e.class.name)}}
    end
    [result,encode(@step),encode(@converted)]
  end
end

codes = ["sink(a: (@step = 1), **h, b: (@step = 2))",
         "{a: (@step = 1), **h, b: (@step = 2)}","sink(**h)","{**h}"]
data = codes.map do |code|
  src = "def f(h); #{code}; end"
  p = Prism.parse(src)
  raise unless p.success?
  JSON.generate(Lower.new(Digest::SHA256.hexdigest(src)).expr(p.value.statements.body.first.body))+"\n"
end
out,status = Open3.capture2("lean","--run","KeywordFixture.lean",stdin_data:data.join)
abort out unless status.success?
results = out.lines.map { |l| JSON.parse(l) }.each_slice(8).to_a
raise unless results.size == codes.size
codes.zip(results).each do |code,actual|
  expected = %i[nil empty hash convert wrong raise].map { |mode| KeywordFixture.new.run(code,mode) }
  raise [code,expected.zip(actual).reject { |a,b| a == b }.first].inspect unless expected == actual.take(6)
  raise unless actual.last(2).all? { |o,*| o == "unknown" }
end
puts "MRI keyword/hash 24, raised 8, missing or unsupported 8"
