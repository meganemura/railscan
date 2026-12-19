require "action_dispatch"
require "json"

# Exercise real body= -> Buffer#each -> each_chunk -> source.each.
# Trace records are counterexample witnesses, not a method inventory.
def probe(kind)
  input = ["ok"]
  case kind
  when :plain
  when :integer
    def input.each
      yield("ok") << 65
    end
  when :string
    def input.each
      yield("ok") << "!"
    end
  when :symbol
    def input.each
      yield("ok") << :foreign
    end
  end
  response = ActionDispatch::Response.new(200,{},input)
  buffer = response.stream
  raise unless buffer.is_a?(ActionDispatch::Response::Buffer)
  before = [response.method(:body_parts),buffer.method(:each),input.method(:each)]
  stages = []
  sample = lambda do
    raise unless response.stream.equal?(buffer) && buffer.instance_variable_get(:@buf).equal?(input)
    raise unless before == [response.method(:body_parts),buffer.method(:each),input.method(:each)]
    calls = []
    trace = TracePoint.new(:call,:c_call) do |t|
      calls << t.method_id if (t.self.equal?(buffer) || t.self.equal?(input)) &&
        [:each,:each_chunk].include?(t.method_id)
    end
    result = trace.enable { response.body_parts }
    stages << [!buffer.instance_variable_get(:@str_body).nil?,calls,result]
  end
  sample.call
  response.body
  sample.call
  begin
    buffer.body
    raise if kind == :symbol
  rescue TypeError
    raise unless kind == :symbol
  end
  sample.call
  buffer.write("z")
  sample.call
  expected = case kind
  when :plain then [["ok"],["ok"],["ok"],["ok","z"]]
  when :integer then [["ok",65],["ok",65],["okA"],["ok",65]]
  when :string then [["ok","!"],["ok","!"],["ok!"],["ok","!"]]
  when :symbol then Array.new(4) { ["ok",:foreign] }
  end
  raise stages.inspect unless stages.map(&:last) == expected
  stages.each_with_index do |(cached,calls,_),i|
    raise unless cached == (i == 2 && kind != :symbol)
    raise unless calls == (cached ? [:each] : [:each,:each_chunk,:each])
  end
  puts JSON.generate(kind:,stages:)
end
[:plain,:integer,:string,:symbol].each { probe(_1) }
