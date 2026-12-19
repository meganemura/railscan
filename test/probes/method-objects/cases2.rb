# [name, source, run-time expression, target]: the type written for the target must hold the value.
# A method-object maker name (method, instance_method) that is aliased or
# redefined to class_eval/module_eval runs the block with no argument,
# bypassing ClosedWorld.method_object? (which returns false for empty args).
MAKER_ALIAS_BASE = "class A\n  def title = \"t\"\n  def label = title\nend\nclass B < A\nend\n"
CASES = [
  ["PA1 alias instance_method to class_eval with block", "#{MAKER_ALIAS_BASE}class Module\n  alias_method :instance_method, :class_eval\nend\nB.instance_method { def title = 1 }\n", "B.new.label", "::A#label"],
  ["PA2 alias method to class_eval with block", "#{MAKER_ALIAS_BASE}class B\n  class << self\n    alias_method :method, :class_eval\n  end\nend\nB.method { def title = 1 }\n", "B.new.label", "::A#label"],
  ["PA3 alias instance_method to module_eval on class B", "#{MAKER_ALIAS_BASE}class B\n  class << self\n    alias_method :instance_method, :module_eval\n  end\nend\nB.instance_method { def title = 1 }\n", "B.new.label", "::A#label"],
  ["PA4 send alias_method instance_method to class_eval", "#{MAKER_ALIAS_BASE}Module.send(:alias_method, :instance_method, :class_eval)\nB.instance_method { def title = 1 }\n", "B.new.label", "::A#label"],
  ["PA5 define_singleton_method instance_method calls class_eval", "#{MAKER_ALIAS_BASE}class B\n  def self.instance_method(&blk) = class_eval(&blk)\nend\nB.instance_method { def title = 1 }\n", "B.new.label", "::A#label"],
  ["PA6 send of aliased instance_method with block (control)", "#{MAKER_ALIAS_BASE}class Module\n  alias_method :instance_method, :class_eval\nend\nB.send(:instance_method) { def title = 1 }\n", "B.new.label", "::A#label"],
  ["PA7 module_eval via two-hop alias to instance_method", "#{MAKER_ALIAS_BASE}class Module\n  alias_method :grab, :class_eval\n  alias_method :instance_method, :grab\nend\nB.instance_method { def title = 1 }\n", "B.new.label", "::A#label"],
  ["PA8 send of method with no arg (aliased to class_eval)", "#{MAKER_ALIAS_BASE}class B\n  class << self\n    alias_method :method, :class_eval\n  end\nend\nB.send(:method) { def title = 1 }\n", "B.new.label", "::A#label"]
].freeze
