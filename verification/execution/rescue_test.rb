require_relative "lower"
require "open3"

class Handlers
  class Miss
    def self.===(ex)
      Thread.current[:tested] << "Miss"
      false
    end
  end
  class Hit
    def self.===(ex)
      Thread.current[:tested] << "Hit"
      true
    end
  end
  class Crash
    def self.===(ex)
      Thread.current[:tested] << "Crash"
      raise "match failed"
    end
  end

  def observe(body)
    Thread.current[:tested] = []
    context = binding
    result = begin
      value = context.eval(body)
      {"normal"=>{"v"=>encode(value)}}
    rescue RuntimeError => e
      {"raised"=>{"e"=>encode(e.message)}}
    end
    error = context.local_variable_get(:error) if context.local_variable_defined?(:error)
    [result,Thread.current[:tested].map { |x| encode(x) },encode(@done),encode(error&.message)]
  end
  def encode(v)
    v.nil? ? "null" : {"str"=>{"s"=>v}}
  end
end

def lower(body)
  src = "def f; #{body}; end"
  p = Prism.parse(src)
  raise unless p.success?
  Lower.new(Digest::SHA256.hexdigest(src)).expr(p.value.statements.body.first.body)
end

bodies = [
  'begin; "ok"; rescue Crash; "no"; end',
  'begin; raise "a"; rescue Miss; "no"; rescue Hit => error; error.message; end',
  'begin; raise "a"; rescue Hit, Crash; "first"; end',
  'begin; raise "a"; rescue Miss, Hit => error; "second"; end',
  'begin; raise "a"; rescue Miss; "no"; end',
  'begin; raise "a"; rescue Miss; "no"; rescue => error; error.message; end',
  'begin; raise "a"; rescue Hit => error; raise "inside"; rescue Hit; "no"; end',
  'begin; raise "a"; rescue Crash; "no"; rescue Hit; "no"; end',
  'begin; raise "a"; rescue Miss; "no"; rescue Hit; "caught"; ensure; @done = "yes"; end',
  'begin; raise "a"; rescue Crash; "no"; ensure; @done = "yes"; end',
  'begin; raise "a"; rescue Hit => error; nil; end; error.message'
]
data = bodies.map { |b| JSON.generate(lower(b))+"\n" }.join
out,status = Open3.capture2("lean","--run","CheckRescue.lean",stdin_data:data)
abort out unless status.success?
rows = out.lines.map { |l| JSON.parse(l) }.each_slice(2).to_a
raise unless rows.size == bodies.size
bodies.zip(rows).each do |body,(observed,missing)|
  expected = Handlers.new.observe(body)
  raise [body,expected,observed].inspect unless observed == expected
  raise unless expected[1].empty? ? missing == expected : missing.first == "unknown"
end
["*classes", "lookup()", "Hit => @slot"].each do |pattern|
  begin
    lower("begin; nil; rescue #{pattern}; nil; end")
    raise "missing rejection"
  rescue Lower::Unsupported
  end
end
puts "MRI #{rows.size}, missing matches #{rows.size-1}, rejected 3"
