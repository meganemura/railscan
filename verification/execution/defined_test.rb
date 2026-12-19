require_relative "lower"
require "open3"

class Memo
  def initialize(mode)
    @mode = mode
  end
  def compute
    @count = (@count || 0) + 1
    raise "raised" if @mode == :raise
    @mode
  end
  def fetch_twice
    results = 2.times.map do
      v = fetch
      value = case v
              when nil then "null"
              when false then {"bool"=>{"b"=>false}}
              when 0 then {"num"=>{"i"=>0}}
              else raise "unexpected"
              end
      {"normal"=>{"v"=>value}}
    rescue RuntimeError => e
      raise unless e.message == "raised"
      {"raised"=>{"e"=>{"str"=>{"s"=>e.message}}}}
    end
    results + [instance_variable_defined?(:@memo),{"num"=>{"i"=>@count}}]
  end
end

def lower(text)
  p = Prism.parse(text)
  raise unless p.success?
  Lower.new(Digest::SHA256.hexdigest(text)).expr(p.value.statements.body.first.body)
end
source = "def fetch; unless defined?(@memo); @memo = compute; end; @memo; end"
Memo.class_eval(source)
expected = [nil,false,0,:raise].map { |v| Memo.new(v).fetch_twice }
rows = [lower(source),lower(source.sub("; @memo; end","; @other; end"))]
["defined?(compute)","defined?(nil)","defined?(A)"].each do |expr|
  begin
    lower("def f; #{expr}; end")
    raise "expected refusal"
  rescue Lower::Unsupported
  end
end
ARGV.each do |path|
  JSON.parse(File.read(path)).each do |r|
    rows << r["ir"] if r["ir"] && r["ir"].to_s.include?("definedField")
  end
end
out,status = Open3.capture2("lean","--run","CheckDefined.lean",
                            stdin_data:rows.map { |x| JSON.generate(x)+"\n" }.join)
abort out unless status.success?
results = out.lines.map { |l| JSON.parse(l) }.each_slice(5).to_a
raise [results.first,expected,results[1]].inspect unless results.size == rows.size && results.first == [true,*expected] && results[1].first == false
puts "Four double reads, one changed slot rejected, three unsupported forms rejected"
puts "Application cache shapes #{results.drop(2).count(&:first)}/#{rows.size - 2}"
