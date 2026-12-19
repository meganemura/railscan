# [name, source, run-time expression, target]: the type written for the target must hold the value.
# An alias of define_method on the singleton class is a definer under a new
# name, called directly, by a literal send, or by a computed one.
S = "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\nend\n"
CASES = [
  ["BX2 app definer with a foreign affix", "#{S}class B\n  def self.make_title(n, &b) = define_method(n, &b)\n  send(\"make_#{[:title].first}\", :title) { 1 }\nend\n", "B.new.label", "::A#label"],
  ["BX3 app definer by a bare send", "#{S}class B\n  def self.zap = define_method(:title) { 1 }\n  send([:zap].first)\nend\n", "B.new.label", "::A#label"],
  ["BX4 inherited hook by bare send", "#{S}class B\n  def self.reset = class_eval(\"def title = 1\")\nend\nB.public_send([:reset].first)\n", "B.new.label", "::A#label"],
  ["BX5 alias of define_method affix", "#{S}class B\n  class << self\n    alias zz_def define_method\n  end\n  send(\"zz_#{[:def].first}\", :title) { 1 }\nend\n", "B.new.label", "::A#label"],
  ["BX6 __send__ bare", "#{S}class B\n  def self.zap = define_method(:title) { 1 }\nend\nB.__send__([:zap].first)\n", "B.new.label", "::A#label"],
  ["BX7 bare send reaching attr_writer through an affix", "#{S}class B\n  def self.op_title(n) = alias_method(:title, n)\n  def other = 1\n  send(\"op_#{[:title].first}\", :other)\nend\n", "B.new.label", "::A#label"],
  ["BX5b singleton alias of define_method, called directly", "#{S}class B\n  class << self\n    alias zz_def define_method\n  end\n  zz_def(:title) { 1 }\nend\n", "B.new.label", "::A#label"],
  ["BX5c singleton alias_method of define_method", "#{S}class B\n  singleton_class.alias_method :zz_def, :define_method\n  zz_def(:title) { 1 }\nend\n", "B.new.label", "::A#label"],
  ["BX5d alias in class << self with send literal", "#{S}class B\n  class << self\n    alias zz_def define_method\n  end\n  send(:zz_def, :title) { 1 }\nend\n", "B.new.label", "::A#label"],
]
