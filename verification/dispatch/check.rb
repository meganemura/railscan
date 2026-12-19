# Synthetic regressions only. No product inference.
require "prism"
require_relative "skip"

mod = Module.new
klass = Class.new do
  prepend mod
  def x = 1
end.freeze
obj = klass.new.freeze
raise unless obj.x == 1
mod.include(Module.new { def x = 2 })
raise unless obj.x == 2

klass = Class.new
install = ->(v) { klass.class_eval("def x = #{v}", "same.rb", 3) }
install.call(1)
old = klass.instance_method(:x)
install.call(2)
fresh = klass.instance_method(:x)
raise unless old.source_location == fresh.source_location && old != fresh
raise unless old.bind_call(klass.new) == 1 && fresh.bind_call(klass.new) == 2

events = []
receiver = Object.new
receiver.define_singleton_method(:respond_to_missing?) { |name, *| events << name; true }
receiver.define_singleton_method(:method_missing) { |*| raise }
make = -> { events << :make; receiver }
raise unless defined?(make.call.x)
raise unless events == [:make, :x]
receiver.define_singleton_method(:x) { raise }
events.clear
raise unless defined?(make.call.x)
raise unless events == [:make]

{"false && x" => [:x], "true || x" => [:x], "false || x" => [],
 "if nil; x; else; y; end" => [:x], "unless false; x; else; y; end" => [:y],
 "if flag; x; else; y; end" => []}.each do |src, expected|
  n = Prism.parse(src).value.statements.body.first
  raise src unless Skip.children(n).map(&:name) == expected
end

require_relative "closure"
left = {send: true, chain: [:absent, 1, :unknown], next: [:entry]}
right = {send: true, chain: [2], next: []}
graph = {entry: {send: false, next: [:a, :b]}, a: left, b: right}
check = ->(g, ids = [1, 2]) { Closure.check([:entry], g, ids) }
raise unless check.call(graph) == [1, 2]
raise unless check.call(graph, [1]) == :missing_witness
raise unless check.call(graph, [1, 3]) == :missing_witness
raise unless check.call(graph, [1, 2, 3]) == :stale_witness
raise unless check.call(graph.merge(b: nil)) == :unknown_effect
raise unless check.call(graph.merge(a: left.merge(next: [:external]))) == :unknown_effect
raise unless Closure.check(nil, graph, [1, 2]) == :unknown_domain
[[:unknown, 1], [:undef, 1], [:absent], [:private, 2], [:refined, 2]].each do |chain|
  raise unless check.call(graph.merge(a: left.merge(chain: chain))) == :unknown_lookup
end
raise unless check.call(graph.merge(a: left.merge(chain: [3, 1]))) == :missing_witness
raise unless check.call(graph.merge(a: left.merge(chain: [1, 3]))) == [1, 2]

# Reuse the exact block instruction sequence in two environments.
factory = ->(value) { Class.new { define_method(:x) { value } }.new }
a, b = [true, false].map(&factory)
raise unless a.method(:x).source_location == b.method(:x).source_location
raise unless RubyVM::InstructionSequence.of(a.method(:x)) == RubyVM::InstructionSequence.of(b.method(:x))
raise unless a.x && !b.x
puts "ok"
