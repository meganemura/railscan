# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A method-object maker called with no argument that is not Ruby's own maker.
S = "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\nend\n"
CASES = [
  ["MO1 instance_method aliased to class_eval, with a block", "#{S}B.singleton_class.alias_method :instance_method, :class_eval\nB.instance_method { def title = 1 }\n", "B.new.label", "::A#label"],
  ["MO2 method defined to define", "#{S}class B\n  def self.method = define_method(:title) { 1 }\nend\nB.method\n", "B.new.label", "::A#label"],
  ["MO3 method by define_singleton_method", "#{S}B.define_singleton_method(:method) { class_eval(\"def title = 1\") }\nB.method\n", "B.new.label", "::A#label"],
  ["MO4 instance_method from an included module", "#{S}module Mk\n  def instance_method = define_method(:title) { 1 }\nend\nB.extend(Mk)\nB.instance_method\n", "B.new.label", "::A#label"],
  ["MO5 method via method_missing", "#{S}class B\n  def self.method_missing(n, *) = n == :zz ? define_method(:title) { 1 } : super\n  def self.respond_to_missing?(*) = true\n  singleton_class.send(:undef_method, :method)\n  def self.method(*) = zz\nend\nB.method\n", "B.new.label", "::A#label"],
  ["MO6 public_method with no argument and a block", "#{S}B.singleton_class.alias_method :public_method, :module_eval\nB.public_method { def title = 1 }\n", "B.new.label", "::A#label"],
]
