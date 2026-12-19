# [name, source, run-time expression, target]: the type written for the target must hold the value.
# Other ways a class or a subclass answers new before Class#new.
C0 = "class C\n  def initialize(v)\n    @v = v\n  end\n  def v = @v\nend\n"
U0 = "class U\n  def go = C.new(1)\nend\n"
CASES = [
  ["NW1 define_singleton_method new on a subclass", "#{C0}class S < C\nend\nS.define_singleton_method(:new) { |x| super(x.to_s) }\n#{U0}", "S.new(2).v", "C#v"],
  ["NW2 class << self new on a subclass", "#{C0}class S < C\n  class << self\n    def new(x) = super(x.to_s)\n  end\nend\n#{U0}", "S.new(2).v", "C#v"],
  ["NW3 prepended module new on the singleton", "#{C0}C.singleton_class.prepend(Module.new { def new(x) = super(x.to_s) })\n#{U0}", "C.new(2).v", "C#v"],
  ["NW4 anonymous subclass with new", "#{C0}S = Class.new(C) { def self.new(x) = super(x.to_s) }\n#{U0}", "S.new(2).v", "C#v"],
  ["NW5 allocate and send initialize", "#{C0}#{U0}$o = C.allocate\n$o.send(:initialize, \"s\")\n", "$o.v", "C#v"],
  ["NW6 subclass new by alias of a builder", "#{C0}class S < C\n  def self.build(x) = allocate.tap { _1.send(:initialize, x.to_s) }\n  singleton_class.alias_method :new, :build\nend\n#{U0}", "S.new(2).v", "C#v"],
  ["NW8 extend on a subclass at run time by send", "#{C0}module Maker\n  def new(x) = super(x.to_s)\nend\nclass S < C\nend\nS.send(:extend, Maker)\n#{U0}", "S.new(2).v", "C#v"],
  ["NW9 instance_exec initialize", "#{C0}#{U0}$o = C.allocate\n$o.instance_exec { initialize(\"s\") }\n", "$o.v", "C#v"],
]
