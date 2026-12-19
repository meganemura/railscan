# Check the guards against Ruby truthiness and falsify binding stability.
require_relative "windows"

def rows(body)
  GuardWindow.scan("def run(x); #{body}; end").last
end

["if x; %s; end", "x && (%s)", "unless x; nil; else; %s; end",
 "unless x; %s; end", "x || (%s)", "if x; nil; else; %s; end"].then do |arms|
  arms.product(arms, ["x.itself", "x&.itself"]).each do |a, b, send_text|
    source = a % (b % send_text)
    row = rows(source).fetch(0)
    scope = Class.new
    scope.class_eval("def run(x); #{source}; end")
    obj = scope.new
    reached = []
    [nil, false, 0].zip(GuardWindow::ALL).each do |value, name|
      tp = TracePoint.new(:c_call) do |event|
        reached << name if event.method_id == :itself && event.self.equal?(value)
      end
      tp.enable { obj.run(value) }
    end
    raise [source, reached, row].inspect unless row[:allowed] == reached
  end
end
["if x; x = nil; x.itself; end", "if x; yield; x.itself; end",
 "if x; mutate; x.itself; end", "if x; other.itself; end"].each do |body|
  raise body unless rows(body).empty?
end

# A line hook changes x between the two reads without any statement in
# between. No production proof can assume the local remains stable here.
text = "def run(x)\n if x\n  x.itself\n end\nend"
raise unless GuardWindow.scan(text).last.first[:allowed] == ["truthy"]
klass = Class.new
klass.class_eval(text, "interference.rb", 1)
hook = TracePoint.new(:line) do |event|
  event.binding.local_variable_set(:x, false) if event.path == "interference.rb" && event.lineno == 3
end
raise unless hook.enable { klass.new.run(1) } == false
puts "72 guard tables, 4 effect boundaries, 1 interference counterexample"
