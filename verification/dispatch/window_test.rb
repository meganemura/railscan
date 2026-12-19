# Between receiver creation and lookup, implicit coercions can change dispatch.
require "prism"
require_relative "window"

def reason(src)
  result = Prism.parse(src)
  raise src unless result.success?
  Window.reason(result.value.statements.body.last)
end

klass = Class.new { def x(*) = 1 }
o = klass.new
raise unless o.x(klass.class_eval("def x(*) = 2")) == 2
raise unless o.x(o.define_singleton_method(:x) { |*| 3 }) == 3
arg = Object.new
arg.define_singleton_method(:to_a) { o.define_singleton_method(:x) { |*| 4 }; [] }
raise unless o.x(*arg) == 4
arg.define_singleton_method(:to_proc) { o.define_singleton_method(:x) { |*| 5 }; proc {} }
raise unless o.x(&arg) == 5
{"o.x" => :empty, "arg = nil; o.x(arg, 3)" => :simple,
 "o.x(klass.class_eval(src))" => :open, "o.x(o.define_singleton_method(:x){3})" => :open,
 "o.x(*arg)" => :open, "o.x(&arg)" => :block, "o.x(**arg)" => :open,
 'o.x("#{arg}")' => :open}.each { |src, expected| raise src unless reason(src) == expected }
puts "window ok"
