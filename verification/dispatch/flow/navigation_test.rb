# Use only generated calls. Test both missed nil guards and over-pruning.
require_relative "navigation"
events = []
obj = Object.new
obj.define_singleton_method(:echo) { |v| events << v; self }
x = obj
raise unless x&.echo(x = nil)&.echo(2).equal?(obj)
raise unless x.nil? && events == [nil, 2]
events.clear
raise unless x&.echo(events << :first)&.echo(events << :second).nil? && events.empty?
raise unless false&.itself == false
raise unless (x&.echo(1)).nil?
raise unless x&.echo(1).itself.nil?
["&.", "."].repeated_permutation(4) do |ops|
  code = "nil" + ops.map { |op| "#{op}itself" }.join
  spans = Navigation.scan(code)
  raise unless spans.count { _1[:direct_nil] } == ops.take_while { _1 == "&." }.size
  hits = 0
  tracer = TracePoint.new(:c_call) { |t| hits += 1 if t.method_id == :itself }
  tracer.enable { eval(code) }
  raise unless hits == ops.count(".")
end
puts "16 mixed chains, nil skips, false dispatch and argument mutation ok"
