require_relative "witness"
require "open3"

def run_lean(file, rows)
  data = rows.map { |r| JSON.generate(r) << "\n" }.join
  out, status = Open3.capture2("lean", "--run", file, stdin_data: data)
  abort out unless status.success?
  out.lines.map { |l| JSON.parse(l) }
end

def pair(text)
  result = Prism.parse(text)
  raise unless result.success?
  Witness.pair(result.value.statements.body.fetch(0), Digest::SHA256.hexdigest(text))
end

class Fixture
  attr_reader :seen
  def initialize(x)
    @a = x
  end
  def touch
    @seen = true
  end
  def boom
    @seen = true
    raise "stop"
  end
end

def val(v)
  case v
  when true, false then {"bool"=>{"b"=>v}}
  when nil then "null"
  when Fixture then {"obj"=>{"id"=>1}}
  else raise
  end
end

expected = []
rows = ["x && touch", "@a || boom", "x ? true : nil", "self.touch", "nil&.boom",
        "self&.boom", "false && boom", "x || @a && touch", "x ? boom : @a",
        "x", "@a", "self", "self.touch && false", "@seen = x", "@seen = boom", "z = @a", "@seen ||= x", "@seen &&= boom", "@a ||= touch", "@a &&= boom"].map do |expr|
  text = "def f(x); #{expr}; end"
  Fixture.class_eval(text)
  [nil,false,true,:self].each do |x|
    obj = Fixture.new(x)
    if x == :self
      x = obj
      obj.instance_variable_set(:@a, obj)
    end
    outcome = begin
      {"normal"=>{"v"=>val(obj.f(x))}}
    rescue RuntimeError => e
      raise unless e.message == "stop"
      {"raised"=>{"e"=>{"str"=>{"s"=>"RuntimeError"}}}}
    end
    expected << [outcome, val(obj.seen)]
  end
  pair(text)
end
actual = run_lean("FixtureTranslation.lean", rows)
abort (actual.zip(expected).find { |a,b| a != b }).inspect unless actual == expected
bad = [0,1,2,3,4,5,8].map { |i| Marshal.load(Marshal.dump(rows[i])) }
roots = bad.map { |r| r[:ir][:node][:xs][0][:node] }
roots[0][:op] = "or"
roots[1][:xs].pop
roots[2][:xs][1,2] = roots[2][:xs].last(2).reverse
roots[3][:arg] += "0"
roots[4][:op] = "call"
roots[5][:arg].sub!("boom","touch")
roots[6][:xs] << roots[6][:xs].first
raise unless run_lean("CheckTranslation.lean", bad) == [false]*bad.size
["x += 1", "x.foo(1)", "return x", "yield", "1"].each do |term|
  begin
    pair("def f(x); #{term}; end")
    raise "accepted #{term}"
  rescue Witness::Unsupported
  end
end
puts "MRI #{actual.size}, raised #{actual.count { |o,_| o.key?("raised") }}, rejected #{bad.size} mutations and 5 unsupported forms"

ARGV.each do |root|
  total = lowered = 0
  candidates = []
  Dir.glob(File.join(root,"**","*.rb")).sort.each do |file|
    bytes = File.binread(file)
    tree = Prism.parse(bytes)
    abort file unless tree.success?
    sha = Digest::SHA256.hexdigest(bytes)
    Inventory.walk(tree.value) do |d,*|
      total += 1
      begin
        Lower.new(sha).expr(d.body)
        lowered += 1
        candidates << Witness.pair(d, sha)
      rescue Lower::Unsupported, Witness::Unsupported
        next
      end
    end
  end
  results = run_lean("CheckTranslation.lean", candidates)
  raise unless results.size == candidates.size && total > 0
  puts "#{root}: defs #{total}, lowered #{lowered}, witnesses #{results.size}, accepted #{results.count(true)}, mismatches #{results.count(false)}"
end
