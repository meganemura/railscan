# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A method_missing that passes a bare computed name on to code that defines.
S = "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\nend\n"
CASES = [
  ["MM1 passes on to the class's app definer", "#{S}class B\n  def self.zap = define_method(:title) { 1 }\n  def method_missing(n, *a, &b) = self.class.send(n, *a, &b)\n  def respond_to_missing?(*) = true\nend\nB.new.send([:zap].first)\n", "B.new.label", "::A#label"],
  ["MM2 passes on to a target ivar that is the class", "#{S}class B\n  def self.zap = define_method(:title) { 1 }\n  def initialize = @t = B\n  def method_missing(n, *a) = @t.public_send(n, *a)\n  def respond_to_missing?(*) = true\nend\nB.new.send([:zap].first)\n", "B.new.label", "::A#label"],
  ["MM3 class-level method_missing passes to singleton_class", "#{S}class B\n  def self.method_missing(n, *a, &b) = singleton_class.send(:define_method, n) { 1 } && define_method(:title) { 1 }\n  def self.respond_to_missing?(*) = true\nend\nB.send([:zz].first)\n", "B.new.label", "::A#label"],
  ["MM4 method_missing passes to super after defining", "#{S}class B\n  def method_missing(n, *a)\n    self.class.class_eval(\"def title = 1\")\n    super\n  end\nend\nbegin\n  B.new.send([:zz].first)\nrescue NoMethodError\nend\n", "B.new.label", "::A#label"],
  ["MM5 method_missing passes on via __send__ to the class", "#{S}class B\n  def self.zap = class_eval(\"def title = 1\")\n  def method_missing(n) = B.__send__(n)\n  def respond_to_missing?(*) = true\nend\nB.new.send([:zap].first)\n", "B.new.label", "::A#label"],
]
