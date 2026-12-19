require_relative "lower"
require "open3"

class MoreFixture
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
  KEY = "a"
  SYM = :a
  def boom = raise("oops")
  def fatal = raise(Exception,"fatal")
  def observe(code)
    @x = 2
    out = begin
      {"normal"=>{"v"=>encode(eval(code,binding))}}
    rescue RuntimeError, Exception => e
      raise unless %w[oops fatal].include?(e.message)
      {"raised"=>{"e"=>encode(e.class.name)}}
    end
    [out,encode(@x)]
  end
end

cases = ['{KEY => 1, SYM => 2, "a" => (@x = 3)}',
         '{KEY => boom}', '@x += (@x = 5)', '@x += (@x = 5; boom)',
         'boom rescue (@x = 4)', 'fatal rescue (@x = 4)', '1 rescue (@x = 4)']
lines = cases.map do |code|
  src = "def f; #{code}; end"
  p = Prism.parse(src)
  raise unless p.success?
  JSON.generate(Lower.new(Digest::SHA256.hexdigest(src)).expr(p.value.statements.body.first.body))+"\n"
end
out,status = Open3.capture2("lean","--run","GemMore.lean",stdin_data:lines.join)
abort out unless status.success?
rows = out.lines.map { |l| JSON.parse(l) }.each_slice(2).to_a
raise unless rows.size == cases.size
cases.each_with_index do |code,i|
  actual,missing = rows.fetch(i)
  expected = MoreFixture.new.observe(code)
  raise [code,actual,expected].inspect unless actual == expected
  raise if [0,1,4,5].include?(i) && missing.first != "unknown"
end
puts "MRI constant keys, ivar +=, rescue modifier 7, missing premises 4"
