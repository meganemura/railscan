require_relative "lower"
require "open3"

class UnpackFixture
  def initialize(mode)
    @mode = mode
    @b = 8
  end

  def produce
    @made = (@made || 0) + 1
    @rhs = case @mode
           when :empty then []
           when :short then [1]
           when :long then [1,2,3]
           when :scalar then 7
           else
             obj = Object.new
             conversion = method(:convert)
             obj.define_singleton_method(:to_ary) { conversion.call }
             obj
           end
  end

  def convert
    raise "called twice" if @converted
    @converted = true
    case @mode
    when :convert then [4,5]
    when :decline then nil
    when :wrong then 7
    when :raise then raise "conversion"
    end
  end

  def encode(value)
    case value
    when nil then "null"
    when Integer then {"num"=>{"i"=>value}}
    when true then {"bool"=>{"b"=>true}}
    when Array then {"array"=>{"vs"=>value.map { |v| encode(v) }}}
    else
      raise unless value.equal?(@rhs)
      {"obj"=>{"id"=>1}}
    end
  end

  def probe(text)
    a = 9
    ctx = binding
    result = begin
      v = ctx.eval(text)
      raise "not the RHS" unless v.equal?(@rhs)
      {"normal"=>{"v"=>encode(v)}}
    rescue RuntimeError,TypeError => e
      raise unless e.is_a?(TypeError) || e.message == "conversion"
      {"raised"=>{"e"=>{"str"=>{"s"=>e.class.name}}}}
    end
    [result,encode(a),encode(@b),encode(@made),encode(@converted)]
  end
end

def compile(text)
  code = "def f(a); #{text}; end"
  p = Prism.parse(code)
  raise unless p.success?
  Lower.new(Digest::SHA256.hexdigest(code)).expr(p.value.statements.body.first.body)
end

examples = ["a, @b = produce","a, a = produce","@b, a = produce","a, = produce"]
data = examples.map { |text| JSON.generate(compile(text))+"\n" }.join
out,status = Open3.capture2("lean","--run","CheckUnpack.lean",stdin_data:data)
abort out unless status.success?
results = out.lines.map { |l| JSON.parse(l) }.each_slice(10).to_a
raise unless results.size == examples.size
examples.zip(results).each do |text,actual|
  expected = %i[empty short long scalar convert decline raise wrong].map do |mode|
    UnpackFixture.new(mode).probe(text)
  end
  raise [text,expected.zip(actual).reject { |a,b| a == b }].inspect unless actual.take(8) == expected
  raise unless actual.last(2).all? { |o,a,b,*| o == "unknown" && a == {"num"=>{"i"=>9}} && b == {"num"=>{"i"=>8}} }
end
["a,*b = produce", "(a,b),c = produce", "self.a,b = produce", "a[0],b = produce"].each do |text|
  begin
    compile(text)
    raise "missing refusal"
  rescue Lower::Unsupported
  end
end
puts "MRI 32 including 8 conversion failures, missing contracts 8, unsupported targets 4"
