require_relative "lower"
require "open3"

class TupleFixture
  def feed
    value = yield @item
    @finished = true
    value
  end
  def encode(v)
    case v
    when Integer then {"num"=>{"i"=>v}}
    when Array then {"array"=>{"vs"=>v.map { |x| encode(x) }}}
    when nil then "null"
    when true then {"bool"=>{"b"=>true}}
    else raise TypeError
    end
  end
  def run(text,item)
    @item = item
    a,b,seen = 9,8,nil
    ctx = binding
    exit_value = begin
      {"normal"=>{"v"=>encode(ctx.eval(text))}}
    rescue RuntimeError => e
      {"raised"=>{"e"=>{"str"=>{"s"=>e.message}}}}
    end
    [exit_value,encode(a),encode(b),encode(seen),encode(@finished)]
  end
end

def lower(text)
  src = "def f(a,b,seen); #{text}; end"
  p = Prism.parse(src)
  raise unless p.success?
  Lower.new(Digest::SHA256.hexdigest(src)).expr(p.value.statements.body.first.body)
end
obj = Object.new
def obj.to_ary = [6,7]
bad = Object.new
def bad.to_ary = raise("conversion")
items = [[],1,[2],[3,4,5],obj,bad]
texts = ["feed { |a,b| seen = [a,b] }","feed { |a,b,c| seen = [a,b,c] }",
         "feed { |a,b| seen = a; next b }","feed { |a,b| seen = b; break a }",
         'feed { |a,b| seen = a; raise "body" }']
data = texts.map { |text| JSON.generate(lower(text))+"\n" }.join
out,status = Open3.capture2("lean","--run","TupleFixture.lean",stdin_data:data)
abort out unless status.success?
actual = out.lines.map { |l| JSON.parse(l) }
expected = texts.product(items).map { |text,item| TupleFixture.new.run(text,item) }
raise actual.zip(expected).reject { |a,b| a == b }.first.inspect unless actual == expected
%w[a,*b a,b=1 (a,b),c _,_].each do |args|
  begin
    lower("feed { |#{args}| nil }")
    raise "not rejected"
  rescue Lower::Unsupported
  end
end
puts "MRI #{actual.size}, raised #{actual.count { |x| x.first.key?("raised") }}, unsupported 4"
